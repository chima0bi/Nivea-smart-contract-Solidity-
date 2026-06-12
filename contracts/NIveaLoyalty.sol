// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/ERC20Burnable.sol";
import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/utils/Pausable.sol";

/**
 * @title NiveaLoyaltyToken (NLT)
 * @notice ERC-20 loyalty token for Nivea's reward ecosystem.
 *         - Earned via fiat purchases (minted by backend oracle)
 *         - Spent to buy Roll-On (tokens burned)
 *         - Non-transferable between users (soulbound-style) to drive sales
 *         - Tier system: Bronze → Silver → Gold → Diamond → Platinum → Amethyst
 *         - Product returns handled on-chain
 */
contract NiveaLoyaltyToken is ERC20, ERC20Burnable, AccessControl, ReentrancyGuard, Pausable {

    // ─── Roles ───────────────────────────────────────────────────────────────
    bytes32 public constant MINTER_ROLE   = keccak256("MINTER_ROLE");   // backend oracle
    bytes32 public constant ADMIN_ROLE    = keccak256("ADMIN_ROLE");    // Nivea admin
    bytes32 public constant PAUSER_ROLE   = keccak256("PAUSER_ROLE");

    // ─── Tier System ─────────────────────────────────────────────────────────
    enum Tier { Bronze, Silver, Gold, Diamond, Platinum, Amethyst }

    // Cumulative points (in USD cents worth of products) needed to reach each tier
    uint256[6] public tierThresholds = [
        0,          // Bronze      (default)
        5_000,      // Silver      $50
        15_000,     // Gold        $150
        40_000,     // Diamond     $400
        100_000,    // Platinum    $1,000
        250_000     // Amethyst    $2,500
    ];

    // Token multiplier (basis points, 10000 = 1x). Tokens earned = (price_cents * qty * multiplier) / 10000 / 100
    uint256[6] public tierMultipliers = [
        500,    // Bronze    0.05 tokens per $1
        750,    // Silver    0.075
        1000,   // Gold      0.10
        1500,   // Diamond   0.15
        2000,   // Platinum  0.20
        3000    // Amethyst  0.30
    ];

    // ─── Products ────────────────────────────────────────────────────────────
    enum ProductType { Lotion, Cream, RollOn }

    struct Product {
        uint256 id;
        string  name;
        uint256 priceUsdCents;   // e.g. 599 = $5.99
        ProductType productType;
        bool    active;
        uint256 tokenPrice;      // tokens needed if buying RollOn with tokens (0 for fiat-only)
    }

    mapping(uint256 => Product) public products;
    uint256 public productCount;

    // ─── User State ──────────────────────────────────────────────────────────
    struct UserProfile {
        uint256 cumulativePoints;   // in USD cents, used for tier calculation
        Tier    tier;
        uint256 totalEarned;        // lifetime tokens earned
        uint256 totalSpent;         // lifetime tokens spent on purchases
        uint256 totalBurned;        // lifetime tokens burned
        bool    exists;
    }

    mapping(address => UserProfile) public users;
    address[] public userList;

    // ─── Purchase Records (for returns) ──────────────────────────────────────
    enum PaymentMethod { Fiat, Token }
    enum PurchaseStatus { Active, Returned }

    struct PurchaseRecord {
        uint256 purchaseId;
        address buyer;
        uint256 productId;
        uint256 quantity;
        PaymentMethod paymentMethod;
        uint256 tokensAwarded;      // tokens minted for this fiat purchase
        uint256 tokensBurned;       // tokens burned for token purchase
        uint256 timestamp;
        PurchaseStatus status;
        string  offchainPaymentRef; // Paystack reference
    }

    mapping(uint256 => PurchaseRecord) public purchases;
    uint256 public purchaseCount;

    // user => array of purchaseIds
    mapping(address => uint256[]) public userPurchases;

    // ─── Liquidity Pool ──────────────────────────────────────────────────────
    uint256 public liquidityPool;           // in tokens
    uint256 public constant LP_SHARE_BPS = 2000; // 20% of earned tokens go to LP reserve

    // ─── Events ──────────────────────────────────────────────────────────────
    event ProductCreated(uint256 indexed productId, string name, uint256 priceUsdCents, ProductType productType);
    event ProductUpdated(uint256 indexed productId, uint256 newPrice, bool active);
    event FiatPurchaseRecorded(
        uint256 indexed purchaseId,
        address indexed buyer,
        uint256 productId,
        uint256 quantity,
        uint256 tokensAwarded,
        string  paystackRef
    );
    event TokenPurchase(
        uint256 indexed purchaseId,
        address indexed buyer,
        uint256 productId,
        uint256 quantity,
        uint256 tokensBurned
    );
    event PurchaseReturned(uint256 indexed purchaseId, address indexed buyer, bool tokensReclaimed);
    event TierUpgrade(address indexed user, Tier oldTier, Tier newTier);
    event LiquidityPoolFunded(uint256 amount);

    // ─── Constructor ─────────────────────────────────────────────────────────
    constructor(/*address admin, address minter*/) ERC20("Nivea Loyalty Token", "NLT") {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);// In productionreplace msg.sender with admin, redploy to get new contract address
        _grantRole(ADMIN_ROLE, msg.sender);// In productionreplace msg.sender with admin, redploy to get new contract address
        _grantRole(MINTER_ROLE, msg.sender);// In productionreplace msg.sender with minter, redploy to get new contract address
        _grantRole(PAUSER_ROLE, msg.sender);// In productionreplace msg.sender with minter, redploy to get new contract address

        // Seed products
        _createProduct("Nivea Body Lotion 400ml", 899, ProductType.Lotion, 0);
        _createProduct("Nivea Soft Cream 200ml",  699, ProductType.Cream,  0);
        _createProduct("Nivea Roll-On 50ml",       499, ProductType.RollOn, 50); // 50 NLT
    }

    // ─── Modifiers ───────────────────────────────────────────────────────────
    modifier onlyAdmin() {
        require(hasRole(ADMIN_ROLE, msg.sender), "Not admin");
        _;
    }

    modifier onlyMinter() {
        require(hasRole(MINTER_ROLE, msg.sender), "Not minter");
        _;
    }

    // ─── Soulbound: disable transfers between users ───────────────────────────
    // Tokens can only be minted to users and burned. No peer-to-peer transfers.
    // This forces engagement through purchasing rather than token speculation.
    function transfer(address, uint256) public pure override returns (bool) {
        revert("NLT: tokens are non-transferable");
    }

    function transferFrom(address, address, uint256) public pure override returns (bool) {
        revert("NLT: tokens are non-transferable");
    }

    // ─── Admin: Product Management ───────────────────────────────────────────
    function createProduct(
        string calldata name,
        uint256 priceUsdCents,
        ProductType productType,
        uint256 tokenPrice
    ) external onlyAdmin returns (uint256) {
        return _createProduct(name, priceUsdCents, productType, tokenPrice);
    }

    function _createProduct(
        string memory name,
        uint256 priceUsdCents,
        ProductType productType,
        uint256 tokenPrice
    ) internal returns (uint256) {
        uint256 id = ++productCount;
        products[id] = Product(id, name, priceUsdCents, productType, true, tokenPrice);
        emit ProductCreated(id, name, priceUsdCents, productType);
        return id;
    }

    function updateProduct(
        uint256 productId,
        uint256 newPriceUsdCents,
        uint256 newTokenPrice,
        bool active
    ) external onlyAdmin {
        require(productId > 0 && productId <= productCount, "Invalid product");
        products[productId].priceUsdCents = newPriceUsdCents;
        products[productId].tokenPrice    = newTokenPrice;
        products[productId].active        = active;
        emit ProductUpdated(productId, newPriceUsdCents, active);
    }

    // ─── Minter: Record Fiat Purchase & Mint Tokens ──────────────────────────
    /**
     * @notice Called by the backend oracle after a successful Paystack payment.
     * @param buyer          Wallet address of the customer
     * @param productId      Product purchased
     * @param quantity       Units bought
     * @param paystackRef    Paystack payment reference (for audit)
     */
    function recordFiatPurchase(
        address buyer,
        uint256 productId,
        uint256 quantity,
        string calldata paystackRef
    ) external onlyMinter nonReentrant whenNotPaused returns (uint256 purchaseId) {
        require(buyer != address(0), "Zero address");
        require(productId > 0 && productId <= productCount, "Invalid product");
        require(products[productId].active, "Product inactive");
        require(quantity > 0, "Zero quantity");

        _ensureUser(buyer);

        Product memory p = products[productId];
        UserProfile storage user = users[buyer];

        // Calculate tokens to award
        uint256 tokensToAward = _calculateTokens(p.priceUsdCents, quantity, user.tier);

        // LP slice (20%)
        uint256 lpSlice = (tokensToAward * LP_SHARE_BPS) / 10000;
        uint256 userSlice = tokensToAward - lpSlice;

        // Update cumulative points (in USD cents)
        uint256 pointsEarned = p.priceUsdCents * quantity;
        user.cumulativePoints += pointsEarned;

        // Check tier upgrade
        _checkTierUpgrade(buyer);

        // Mint tokens
        _mint(buyer, userSlice);
        liquidityPool += lpSlice;
        _mint(address(this), lpSlice);

        user.totalEarned += userSlice;

        // Record purchase
        purchaseId = ++purchaseCount;
        purchases[purchaseId] = PurchaseRecord({
            purchaseId:       purchaseId,
            buyer:            buyer,
            productId:        productId,
            quantity:         quantity,
            paymentMethod:    PaymentMethod.Fiat,
            tokensAwarded:    userSlice,
            tokensBurned:     0,
            timestamp:        block.timestamp,
            status:           PurchaseStatus.Active,
            offchainPaymentRef: paystackRef
        });
        userPurchases[buyer].push(purchaseId);

        emit FiatPurchaseRecorded(purchaseId, buyer, productId, quantity, userSlice, paystackRef);
    }

    // ─── Token Purchase: Buy Roll-On with NLT ─────────────────────────────────
    function buyWithTokens(
        uint256 productId,
        uint256 quantity
    ) external nonReentrant whenNotPaused returns (uint256 purchaseId) {
        require(productId > 0 && productId <= productCount, "Invalid product");
        Product memory p = products[productId];
        require(p.active, "Product inactive");
        require(p.productType == ProductType.RollOn, "Only RollOn can be bought with tokens");
        require(p.tokenPrice > 0, "Token price not set");
        require(quantity > 0, "Zero quantity");

        _ensureUser(msg.sender);

        uint256 totalTokenCost = p.tokenPrice * quantity;
        require(balanceOf(msg.sender) >= totalTokenCost, "Insufficient NLT balance");

        // Burn tokens (not locked - permanently destroyed)
        _burn(msg.sender, totalTokenCost);
        users[msg.sender].totalBurned += totalTokenCost;
        users[msg.sender].totalSpent  += totalTokenCost;

        purchaseId = ++purchaseCount;
        purchases[purchaseId] = PurchaseRecord({
            purchaseId:       purchaseId,
            buyer:            msg.sender,
            productId:        productId,
            quantity:         quantity,
            paymentMethod:    PaymentMethod.Token,
            tokensAwarded:    0,
            tokensBurned:     totalTokenCost,
            timestamp:        block.timestamp,
            status:           PurchaseStatus.Active,
            offchainPaymentRef: ""
        });
        userPurchases[msg.sender].push(purchaseId);

        emit TokenPurchase(purchaseId, msg.sender, productId, quantity, totalTokenCost);
    }

    // ─── Returns ─────────────────────────────────────────────────────────────
    /**
     * @notice Initiate a product return.
     *         - Fiat purchase: user must have enough tokens to burn back the awarded amount.
     *         - Token purchase: burned tokens are re-minted to user.
     * @param purchaseId  The purchase to return
     */
    function returnPurchase(uint256 purchaseId) external nonReentrant whenNotPaused {
        PurchaseRecord storage rec = purchases[purchaseId];
        require(rec.buyer == msg.sender, "Not your purchase");
        require(rec.status == PurchaseStatus.Active, "Already returned");

        if (rec.paymentMethod == PaymentMethod.Fiat) {
            // User must return the tokens they earned
            require(balanceOf(msg.sender) >= rec.tokensAwarded, "Must return earned tokens");
            _burn(msg.sender, rec.tokensAwarded);

            // Reverse cumulative points
            Product memory p = products[rec.productId];
            uint256 pointsToDeduct = p.priceUsdCents * rec.quantity;
            if (users[msg.sender].cumulativePoints >= pointsToDeduct) {
                users[msg.sender].cumulativePoints -= pointsToDeduct;
            } else {
                users[msg.sender].cumulativePoints = 0;
            }
            users[msg.sender].totalEarned = users[msg.sender].totalEarned >= rec.tokensAwarded
                ? users[msg.sender].totalEarned - rec.tokensAwarded : 0;

            // Re-check tier (may downgrade)
            _checkTierUpgrade(msg.sender);

        } else {
            // Token purchase return: re-mint the burned tokens
            _mint(msg.sender, rec.tokensBurned);
            users[msg.sender].totalBurned = users[msg.sender].totalBurned >= rec.tokensBurned
                ? users[msg.sender].totalBurned - rec.tokensBurned : 0;
            users[msg.sender].totalSpent = users[msg.sender].totalSpent >= rec.tokensBurned
                ? users[msg.sender].totalSpent - rec.tokensBurned : 0;
        }

        rec.status = PurchaseStatus.Returned;
        emit PurchaseReturned(purchaseId, msg.sender, true);
    }

    // ─── View Helpers ─────────────────────────────────────────────────────────
    function getUserTier(address user) external view returns (Tier) {
        return users[user].tier;
    }

    function getUserProfile(address user) external view returns (
        uint256 balance,
        Tier tier,
        uint256 cumulativePoints,
        uint256 totalEarned,
        uint256 totalSpent,
        uint256 totalBurned,
        uint256 pointsToNextTier
    ) {
        UserProfile memory u = users[user];
        balance          = balanceOf(user);
        tier             = u.tier;
        cumulativePoints = u.cumulativePoints;
        totalEarned      = u.totalEarned;
        totalSpent       = u.totalSpent;
        totalBurned      = u.totalBurned;
        pointsToNextTier = _pointsToNextTier(u.tier, u.cumulativePoints);
    }

    function getUserPurchases(address user) external view returns (uint256[] memory) {
        return userPurchases[user];
    }

    function getPurchase(uint256 purchaseId) external view returns (PurchaseRecord memory) {
        return purchases[purchaseId];
    }

    function getAllProducts() external view returns (Product[] memory) {
        Product[] memory all = new Product[](productCount);
        for (uint256 i = 1; i <= productCount; i++) {
            all[i - 1] = products[i];
        }
        return all;
    }

    function calculateTokensPreview(
        uint256 productId,
        uint256 quantity,
        address buyer
    ) external view returns (uint256 tokensForUser, uint256 lpSlice, Tier currentTier) {
        require(productId > 0 && productId <= productCount, "Invalid product");
        Product memory p = products[productId];
        currentTier = users[buyer].tier;
        uint256 total = _calculateTokens(p.priceUsdCents, quantity, currentTier);
        lpSlice = (total * LP_SHARE_BPS) / 10000;
        tokensForUser = total - lpSlice;
    }

    // ─── Internal Helpers ────────────────────────────────────────────────────
    function _calculateTokens(
        uint256 priceUsdCents,
        uint256 quantity,
        Tier tier
    ) internal view returns (uint256) {
        // tokens = (price_cents * qty * multiplier_bps) / 10000 / 100
        // divide by 100 to convert cents → dollars, multiplier in BPS
        uint256 mult = tierMultipliers[uint256(tier)];
        return (priceUsdCents * quantity * mult) / (10000 * 100);
    }

    function _checkTierUpgrade(address userAddr) internal {
        UserProfile storage u = users[userAddr];
        Tier oldTier = u.tier;
        Tier newTier = _computeTier(u.cumulativePoints);
        if (newTier != oldTier) {
            u.tier = newTier;
            emit TierUpgrade(userAddr, oldTier, newTier);
        }
    }

    function _computeTier(uint256 points) internal view returns (Tier) {
        for (uint256 i = 5; i >= 1; i--) {
            if (points >= tierThresholds[i]) return Tier(i);
        }
        return Tier.Bronze;
    }

    function _pointsToNextTier(Tier tier, uint256 points) internal view returns (uint256) {
        if (tier == Tier.Amethyst) return 0;
        uint256 nextThreshold = tierThresholds[uint256(tier) + 1];
        return nextThreshold > points ? nextThreshold - points : 0;
    }

    function _ensureUser(address addr) internal {
        if (!users[addr].exists) {
            users[addr].exists = true;
            users[addr].tier   = Tier.Bronze;
            userList.push(addr);
        }
    }

    // ─── Admin Controls ──────────────────────────────────────────────────────
    function pause()   external { require(hasRole(PAUSER_ROLE, msg.sender)); _pause(); }
    function unpause() external { require(hasRole(PAUSER_ROLE, msg.sender)); _unpause(); }

    function updateTierThresholds(uint256[6] calldata thresholds) external onlyAdmin {
        tierThresholds = thresholds;
    }

    function updateTierMultipliers(uint256[6] calldata multipliers) external onlyAdmin {
        tierMultipliers = multipliers;
    }

    function withdrawLiquidityPool(address to, uint256 amount) external onlyAdmin {
        require(amount <= liquidityPool, "Exceeds pool");
        liquidityPool -= amount;
        _transfer(address(this), to, amount);
    }

    function getUserCount() external view returns (uint256) {
        return userList.length;
    }
}
