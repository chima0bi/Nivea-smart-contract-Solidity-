// SPDX-License-Identifier: MIT
pragma solidity ^0.8.34;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/utils/Strings.sol";

contract NiveaCoin is ERC20 {
    // Attach the library functions to the uint256 data type
    using Strings for uint256;

    address payable public owner;
    uint256 public maxSupply;

    // Constants
    uint16 public constant MIN_POINTS = 10_000;
    uint16 public constant MAX_POINTS = 50_000;

    uint256 public redemptionCooldown;

    // Enums
    enum tier {
        TIER_BRONZE,
        TIER_SILVER,
        TIER_GOLD,
        TIER_PLATINUM
    }
    enum redemptionStatus {
        Pending,
        Fulfilled,
        Cancelled
    }

    // Structs
    struct Product {
        string id;
        string imageURI;
        string name;
        uint256 price;
        string category;
        uint256 quantity;
        uint256 totalSold;
        uint256 rewardTokens;
        bool active;
    }

    struct PurchaseRecord {
        string productId;
        uint256 quantitySold;
        uint256 tokenMinted;
        uint256 timestamp;
    }

    struct RedeemableProduct {
        string id;
        string imageURI;
        string name;
        uint256 tokenCost;
        tier minTierRequired;
        uint256 quantity;
        uint256 totalReedeemed;
        bool active;
    }

    struct RedemptionRequest {
        uint256 id;
        address redeemer;
        string redeemableProductId;
        uint256 tokenBurned;
        uint256 timestamp;
        redemptionStatus status;
        // totally optional abeg
        string deliveryNote;
    }

    // Storages
    mapping(string => Product) public products;
    uint256 public productsCount;
    string[] public productsId;

    mapping(string => RedeemableProduct) public redeemableProducts;
    uint256 public redeemableProductsCount;
    string[] public redeemableProductsId;

    mapping(address => PurchaseRecord) purchaseHistory;

    mapping(uint256 => RedemptionRequest) public redemptions;
    uint256 public redemptionCount;

    mapping(address => uint256[]) userRedemptions;
    mapping (address => uint256) lastRedemptionTime;
    mapping (address => uint216) totalTokenBurned;
    mapping (address => uint256) lifeTimeEarned;
    mapping (tier => uint256) tierThreshold;
    mapping (tier => uint256) tierBonusBP;

    // Events
    event ProductAdded(
        string indexed id,
        string name,
        string imageURI,
        uint256 price,
        uint256 rewardToken
    );
    
    event ProductUpdated(
        string indexed id,
        string name,
        string imageURI,
        uint256 price,
        uint256 rewardToken
    );
    
    event ProductDeleted(
        string indexed id
    );
    
    event ProductPurchased(
        string indexed _productId,
        address _buyer,
        uint256 _reward
    );

    event RedeemableProductAdded(
        string indexed id,
        string name,
        string imageURI,
        uint256 price
    );
    
    event RedeemableProductUpdated(
        string indexed id,
        string name,
        string imageURI,
        uint256 price
    );
    
    event RedeemableProductDeleted(
        string indexed id
    );

    constructor(
        string memory _name,
        string memory _symbol,
        uint256 _redemptionCoolDownPeriod
    ) ERC20(_name, _symbol) {
        owner = payable(msg.sender);
        redemptionCooldown = _redemptionCoolDownPeriod;

        tierThreshold[tier.TIER_BRONZE] = 100;
        tierThreshold[tier.TIER_SILVER] = 500;
        tierThreshold[tier.TIER_GOLD] = 2_000;
        tierThreshold[tier.TIER_PLATINUM] = 10_000;

        tierBonusBP[tier.TIER_BRONZE] = 10_500;
        tierBonusBP[tier.TIER_SILVER] = 11_500;
        tierBonusBP[tier.TIER_GOLD] = 12_500;
        tierBonusBP[tier.TIER_PLATINUM] = 15_000;
    }

    // Modifier

    modifier onlyOwner() {
        require(msg.sender == owner, "401: Unauthorized Access!");
        _;
    }

    modifier controlReward(uint256 _value) {
        require(_value >= MIN_POINTS && _value <= MAX_POINTS, "400: Reward token must be between 10,000 and 50,000.");
        _;
    }

    // Functions
    function addProduct(
        string memory _imageURI,
        string memory _name,
        uint256 _price,
        string memory _category,
        uint256 _quantity,
        uint256 _rewardToken
    ) public onlyOwner controlReward(_rewardToken) returns (string memory) {
        require(bytes(_name).length > 0, "400: Invalid param, name missing.");
        require(bytes(_imageURI).length > 0, "400: Invalid param, image URI missing.");
        require(_price > 0, "400: Price cannot be Zero!");
        require(_quantity > 0, "400: Must have item in stock!");

        uint256 idNumber = ++productsCount;
        string memory id = string.concat("nv-prd-", idNumber.toString()); 
        
        products[id] = Product(
            id, 
            _imageURI,
            _name,
            _price,
            _category,
            _quantity,
            0,
            _rewardToken,
            true
        );

        productsId.push(id);

        emit ProductAdded(id, _name, _imageURI, _price, _rewardToken);
        return id;
    }

    function addRedeemableProduct(
        string memory _imageURI,
        string memory _name,
        uint256 _tokenCost,
        tier _minTierRequired,
        uint256 _quantity
    ) public onlyOwner returns (string memory) {
        require(bytes(_name).length > 0, "400: Invalid Param, Name missing");
        require(bytes(_imageURI).length > 0, "400: Invalid Param, Image URI missing");
        require(_tokenCost > 0, "400: tokenCost cannot be Zero!");
        require(_quantity > 0, "400: Quantity cannot be Zero!");
        require(_minTierRequired >= tier.TIER_BRONZE && _minTierRequired <= tier.TIER_PLATINUM, "400: Invalid tier!");

        uint256 idNumber = ++redeemableProductsCount;
        string memory id = string.concat("nv-rmd-", idNumber.toString());

        redeemableProducts[id] = RedeemableProduct(
            id,
            _imageURI,
            _name,
            _tokenCost,
            _minTierRequired,
            _quantity,
            0,
            true
        );

        redeemableProductsId.push(id);

        emit RedeemableProductAdded(
            id,
            _name,
            _imageURI,
            _tokenCost
        );
        return id;
    }

    function updateProduct(
        string calldata _id, 
        string memory _imageURI,
        string memory _name,
        uint256 _price,
        string memory _category,
        uint256 _quantity,
        uint256 _rewardToken,
        bool _isActive
    ) onlyOwner external returns (bool) {
        require(bytes(_id).length > 0, "400: Id is required!");

        Product storage p = products[_id];

        if (bytes(_imageURI).length > 0) {
            p.imageURI = _imageURI;
        }

        if (bytes(_name).length > 0) {
            p.name = _name;
        }

        if (_price > 0) {
            p.price = _price;
        }

        if (bytes(_category).length > 0) {
            p.category = _category;
        }

        if (_quantity > 0) {
            p.quantity = _quantity;
        }

        if (_rewardToken > 0) {
            p.rewardTokens = _rewardToken;
        }

        p.active = _isActive;

        emit ProductUpdated(_id, _name, _imageURI, _price, _rewardToken);

        return true;
    }
    
    function updateRedeemableProduct(
        string calldata _id, 
        string memory _imageURI,
        string memory _name,
        uint256 _tokenCost,
        tier _minTierRequired,
        uint256 _quantity,
        bool _isActive
    ) onlyOwner external returns (bool) {
        require(bytes(_id).length > 0, "400: Id is required!");

        RedeemableProduct storage r = redeemableProducts[_id];

        if (bytes(_imageURI).length > 0) {
            r.imageURI = _imageURI;
        }

        if (bytes(_name).length > 0) {
            r.name = _name;
        }

        if (_tokenCost > 0) {
            r.tokenCost = _tokenCost;
        }

        if (_minTierRequired >= tier.TIER_BRONZE && _minTierRequired <= tier.TIER_PLATINUM) {
            r.minTierRequired = _minTierRequired;
        }

        if (_quantity > 0) {
            r.quantity = _quantity;
        }

        r.active = _isActive;

        emit RedeemableProductUpdated(_id, _name, _imageURI, _tokenCost);

        return true;
    }

    function deleteProduct(string calldata _productId) onlyOwner public returns (bool) {
        require(bytes(_productId).length > 0, "401: Product ID is required!");

        Product memory p = products[_productId];

        if (p.active) return false;

        delete products[_productId]; 

        emit ProductDeleted(_productId);

        return true;
    }

    function deleteRedeemableProduct(string calldata _productId) onlyOwner public returns (bool) {
        require(bytes(_productId).length > 0, "400: Product ID is required!");

        RedeemableProduct memory r = redeemableProducts[_productId];

        if (r.active) return false;

        delete redeemableProducts[_productId]; 
        emit RedeemableProductDeleted(_productId);

        return true;
    }

    function getUserTier(address _user) public view returns (tier) {
        uint256 $e = lifeTimeEarned[_user];
        if ($e >= tierThreshold[tier.TIER_PLATINUM]) return tier.TIER_PLATINUM;
        if ($e >= tierThreshold[tier.TIER_GOLD]) return tier.TIER_GOLD;
        if ($e >= tierThreshold[tier.TIER_SILVER]) return tier.TIER_SILVER;

        return tier.TIER_BRONZE;
    }
    
    function _processPurchase(
        address _buyer,
        string calldata _productId,
        uint256 _productQuantity 
    ) internal {
        Product storage $p = products[_productId];

        require($p.active, "404: Product is not for sale!");
        // require($p.quantity > 0, "Product is Out of Stock");
        // require((($p.quantity - $p.totalSold) >= _productQuantity), "Product stock is not enough!");
        require(
    $p.totalSold + _productQuantity <= $p.quantity,
    "Product stock is not enough!"
);

        tier $tier = getUserTier(_buyer);

        uint256 unitReward;

        if ($tier == tier.TIER_BRONZE) {
            unitReward = $p.rewardTokens;
        } else {
            unitReward = ($p.rewardTokens * tierBonusBP[$tier]) / MIN_POINTS;
        }

        uint256 reward = unitReward * _productQuantity;

        _mint(_buyer, reward); 

        unchecked {
            $p.totalSold += _productQuantity;
        }

        lifeTimeEarned[_buyer] += reward;
        purchaseHistory[_buyer] = PurchaseRecord(
            $p.id,
            _productQuantity,
            reward,
            block.timestamp
        );

        emit ProductPurchased($p.id, _buyer, reward);
    }
}