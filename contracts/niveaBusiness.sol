// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";

contract NiveaCoin is ERC20 {
    address payable public owner;
    uint256 public maxSupply; //since supply is unlimited, does this attribute to individual cap or total cap?

    // Constants
    // uint8 public constant TIER_BRONZE = 1;
    // uint8 public constant TIER_SILVER = 2;
    // uint8 public constant TIER_GOLD = 3;
    // uint8 public constant TIER_PLATINUM = 4;
    uint256 redemptionCoolDown;
    uint16 public constant MIN_POINTS = 10_000;
    uint16 public constant MAX_POINTS = 50_000;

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
        string id; //ID is not a number here, so why need for name again?
        string imageURI;
        bytes32 name; // Value not more than 256 bits (32 bytes)
        uint256 price;
        bytes32 category; // Value not more than 256 bits (32 bytes)
        uint256 quantity; //uint256 quantityAvailable. qtyAvailable + totalSold gives the total number of this product instance since its creation
        uint256 totalSold;
        uint256 rewardTokens; // Base amount of tokens awarded for buying one unit of this product, which is a function of the product's price
        bool active; // Buyable or not
    }

    struct PurchaseRecord {
        string productId; // Points to the id (string) of product being purchased
        uint256 quantitySold;
        uint256 tokenMinted; // points to rewardTokens * tierMultiplier * quantitySold
        uint256 timestamp; // Time of purchase
    }

    struct ReedeemableProduct {
        string id; // Basically the id of all the instances of the product specified to be purchasable with tokens
        string imageURI;
        bytes32 name;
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

    mapping(string => ReedeemableProduct) public redeemableProducts;
    uint256 public reedeemableProductsCount;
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

    constructor(
        string memory _name,
        string memory _symbol,
        uint256 _redemptionCoolDownPeriod
    ) ERC20(_name, _symbol) {
        redemptionCoolDown = _redemptionCoolDownPeriod;

        owner = payable(msg.sender);
        tierThreshold[tier.TIER_BRONZE] = 100;
        tierThreshold[tier.TIER_SILVER] = 500;
        tierThreshold[tier.TIER_GOLD] = 2_000;
        tierThreshold[tier.TIER_PLATINUM] = 10_000;

        tierBonusBP[tier.TIER_BRONZE] = 10_500;
        tierBonusBP[tier.TIER_SILVER] = 11_500;
        tierBonusBP[tier.TIER_GOLD] = 12_500;
        tierBonusBP[tier.TIER_PLATINUM] = 15_500;
    }

    //MODIFIERS

    modifier OnlyOwner() {
        require(msg.sender == owner, "401: Unauthorized Access");
        _;
    }

}