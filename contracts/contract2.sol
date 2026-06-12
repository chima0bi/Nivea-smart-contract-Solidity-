// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";

contract bCalculator is ERC20 {
    address payable public owner;
    string public version = "1.0";

    // ─── Constants ────────────────────────────────────────────────────
    uint256 private constant MAX_RESULTS = 100;
    uint256 private constant MAX_HOLDERS = 500;
    uint256 private constant MIN_SIGNATURES = 2;

    // ─── Reentrancy guard ─────────────────────────────────────────────
    uint256 private _status;
    uint256 private constant _NOT_ENTERED = 1;
    uint256 private constant _ENTERED = 2;

    // ─── State ────────────────────────────────────────────────────────
    mapping(uint256 => uint256) private lastResult;
    uint256 private totalRounds;

    mapping(uint256 => address) private holderList;
    uint256 private totalHolders;
    mapping(address => bool) private isHolder;

    // ─── Mint access control ──────────────────────────────────────────
    bool private _minting;

    // ─── Multi-sig ────────────────────────────────────────────────────
    mapping(address => bool) public isSigner;
    mapping(bytes32 => mapping(address => bool)) public hasApproved;
    mapping(bytes32 => uint256) public approvalCount;
    address[] public signers;

    // ─── Events ───────────────────────────────────────────────────────
    event Result(uint256 _result);
    event TokenCreated(
        uint256 _round,
        uint256 _result,
        address indexed _to,
        uint256 _reward
    );
    event Burn(address indexed _from, uint256 _amount);
    event StartOverProposed(
        bytes32 indexed proposalId,
        address indexed proposedBy
    );
    event StartOverApproved(
        bytes32 indexed proposalId,
        address indexed approvedBy,
        uint256 approvalCount
    );
    event StartOverExecuted(bytes32 indexed proposalId);
    event SignerAdded(address indexed signer);
    event HolderAdded(address indexed holder);
    event HolderRemoved(address indexed holder);

    // ─── Custom errors ────────────────────────────────────────────────
    error NotOwner();
    error NotAuthorized();
    error NotSigner();
    error ArrayCapReached();
    error InsufficientBalance();
    error InvalidAmount();
    error AlreadyApproved();
    error NotEnoughApprovals();
    error ReentrantCall();
    error TransferFailed();
    error AlreadySigner();
    error StateCorrupted();

    // ─── Constructor ──────────────────────────────────────────────────
    constructor() ERC20("Blockchain Calculator", "BLC") {
        owner = payable(msg.sender);
        _status = _NOT_ENTERED;
        isSigner[msg.sender] = true;
        signers.push(msg.sender);
    }

    // ─── Modifiers ────────────────────────────────────────────────────
    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    modifier onlyMathContext() {
        if (!_minting) revert NotAuthorized();
        _;
    }

    modifier onlySigner() {
        if (!isSigner[msg.sender]) revert NotSigner();
        _;
    }

    modifier nonReentrant() {
        if (_status == _ENTERED) revert ReentrantCall();
        _status = _ENTERED;
        _;
        _status = _NOT_ENTERED;
    }

    // ─── Decimals override ────────────────────────────────────────────
    // tokens are whole numbers — no fractional units
    function decimals() public pure override returns (uint8) {
        return 0;
    }

    // ─── SafeMath ─────────────────────────────────────────────────────
    function _safeAdd(uint256 a, uint256 b) internal pure returns (uint256) {
        uint256 c = a + b;
        require(c >= a, "SafeMath: addition overflow");
        return c;
    }

    function _safeSub(uint256 a, uint256 b) internal pure returns (uint256) {
        require(b <= a, "SafeMath: subtraction underflow");
        return a - b;
    }

    function _safeMul(uint256 a, uint256 b) internal pure returns (uint256) {
        if (a == 0) return 0;
        uint256 c = a * b;
        require(c / a == b, "SafeMath: multiplication overflow");
        return c;
    }

    function _safeDiv(uint256 a, uint256 b) internal pure returns (uint256) {
        require(b != 0, "SafeMath: division by zero");
        return a / b;
    }

    // ─── Reward tiers ─────────────────────────────────────────────────
    function _calculateReward(uint256 _res) internal pure returns (uint256) {
        if (_res == 0) return 1;
        if (_res < 100) return 2;
        if (_res < 1000) return 5;
        if (_res < 1000000) return 10;
        return 20;
    }

    // ─── Holder tracking — single entry/exit points ───────────────────
    function _addHolder(address _to) internal {
        if (isHolder[_to]) revert StateCorrupted();
        holderList[totalHolders] = _to;
        totalHolders++;
        isHolder[_to] = true;
        emit HolderAdded(_to);
    }

    function _updateHolderList() internal {
        //
    }

    function _removeHolder(uint256 _index) internal {
        address holder = holderList[_index];
        holderList[_index] = holderList[totalHolders - 1]; // Move last element to gap
        delete holderList[totalHolders - 1];
        delete isHolder[holder];
        totalHolders--;
        emit HolderRemoved(holder);
    }

    // ─── Internal mint ────────────────────────────────────────────────
    function _doMint(address _to, uint256 _amount) internal onlyMathContext {
        if (_amount == 0) revert InvalidAmount();
        if (totalHolders >= MAX_HOLDERS && !isHolder[_to])
            revert ArrayCapReached();

        if (!isHolder[_to]) {
            _addHolder(_to);
        }

        // OZ _mint handles balances, totalSupply, Transfer event
        _mint(_to, _amount);

        emit TokenCreated(totalRounds, lastResult[totalRounds], _to, _amount);
    }

    // ─── CEI-correct record and mint ──────────────────────────────────
    function _recordAndMint(uint256 _res) internal {
        if (totalRounds >= MAX_RESULTS) revert ArrayCapReached();

        // 1. CHECKS  — done by SafeMath and modifiers above

        // 2. EFFECTS — all state updates first
        totalRounds++;
        lastResult[totalRounds] = _res;

        // 3. INTERACTIONS — external calls last
        _minting = true;
        _doMint(msg.sender, _calculateReward(_res));
        _minting = false;

        emit Result(_res);
    }

    // ─── Math functions ───────────────────────────────────────────────
    function addXY(
        uint256 _x,
        uint256 _y
    ) public nonReentrant returns (uint256) {
        uint256 res = _safeAdd(_x, _y);
        _recordAndMint(res);
        return res;
    }

    function subXY(
        uint256 _x,
        uint256 _y
    ) public nonReentrant returns (uint256) {
        uint256 res = _safeSub(_x, _y);
        _recordAndMint(res);
        return res;
    }

    function mulXY(
        uint256 _x,
        uint256 _y
    ) public nonReentrant returns (uint256) {
        uint256 res = _safeMul(_x, _y);
        _recordAndMint(res);
        return res;
    }

    function divXY(
        uint256 _x,
        uint256 _y
    ) public nonReentrant returns (uint256) {
        uint256 res = _safeDiv(_x, _y);
        _recordAndMint(res);
        return res;
    }

    // ─── Burn ─────────────────────────────────────────────────────────
    function burn(uint256 _amount) public onlyOwner nonReentrant {
        if (_amount == 0) revert InvalidAmount();
        if (balanceOf(owner) < _amount) revert InsufficientBalance();

        // OZ _burn handles balances, totalSupply, Transfer event
        _burn(owner, _amount);

        emit Burn(owner, _amount);
    }

    // ─── ETH transfer — single exit point for all ETH movements ───────
    function _transferETH(address payable _to, uint256 _amount) internal {
        (bool success, ) = _to.call{value: _amount}("");
        if (!success) revert TransferFailed();
    }

    function withdrawFees(uint256 _amount) public onlyOwner nonReentrant {
        require(address(this).balance >= _amount, "Insufficient ETH balance");
        _transferETH(owner, _amount);
    }

    // ─── Multi-sig: propose ───────────────────────────────────────────
    function proposeStartOver() public onlySigner returns (bytes32) {
        bytes32 proposalId = keccak256(
            abi.encode("startOver", block.timestamp, msg.sender)
        );

        hasApproved[proposalId][msg.sender] = true;
        approvalCount[proposalId] = 1;

        emit StartOverProposed(proposalId, msg.sender);
        emit StartOverApproved(proposalId, msg.sender, 1);

        return proposalId;
    }

    // ─── Multi-sig: approve ───────────────────────────────────────────
    function approveStartOver(
        bytes32 _proposalId
    ) public onlySigner nonReentrant {
        if (hasApproved[_proposalId][msg.sender]) revert AlreadyApproved();

        // EFFECTS first
        hasApproved[_proposalId][msg.sender] = true;
        approvalCount[_proposalId]++;

        emit StartOverApproved(
            _proposalId,
            msg.sender,
            approvalCount[_proposalId]
        );

        // INTERACTIONS last
        if (approvalCount[_proposalId] >= MIN_SIGNATURES) {
            _executeStartOver(_proposalId);
        }
    }

    // ─── Multi-sig: execute ───────────────────────────────────────────
    function _executeStartOver(bytes32 _proposalId) internal {
        if (approvalCount[_proposalId] < MIN_SIGNATURES)
            revert NotEnoughApprovals();

        for (uint256 i = 0; i < totalHolders; i++) {
            if (!isHolder[holderList[i]]) revert StateCorrupted();
            // burn each holder's balance via OZ _burn
            address holder = holderList[i];
            uint256 holderBalance = balanceOf(holder);
            if (holderBalance > 0) {
                _burn(holder, holderBalance);
            }
            _removeHolder(i);
        }

        // reset counters after loop
        totalHolders = 0;
        totalRounds = 0;

        // totalSupply is now managed by OZ — will be 0 after all burns above

        emit StartOverExecuted(_proposalId);
    }

    // ─── Signer management ────────────────────────────────────────────
    function addSigner(address _signer) public onlyOwner {
        if (isSigner[_signer]) revert AlreadySigner();
        isSigner[_signer] = true;
        signers.push(_signer);
        emit SignerAdded(_signer);
    }

    // ─── View helpers ─────────────────────────────────────────────────
    function getLastResult(uint256 _round) public view returns (uint256) {
        require(totalRounds > 0, "No rounds yet");
        require(_round >= 1 && _round <= totalRounds, "Invalid round");
        return lastResult[_round];
    }

    function isTokenHolder(address _addr) public view onlyOwner returns (bool) {
        return isHolder[_addr];
    }

    function getTotalRounds() public view returns (uint256) {
        return totalRounds;
    }

    function getTotalHolders() public view returns (uint256) {
        return totalHolders;
    }

    function getSigners() public view returns (address[] memory) {
        return signers;
    }

    // ─── Receive ETH ──────────────────────────────────────────────────
    receive() external payable {}
}