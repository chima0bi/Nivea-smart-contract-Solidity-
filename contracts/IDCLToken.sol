// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

/**
* @title Imo Digital City Token (IDCT)
* @dev ERC-20 compliant token for the Imo Digital City ecosystem
* @notice This token represents digital assets in the Imo Digital City project
* @author [Imo Digital City Limited]
*/
contract IDCLToken {
    // Token metadata
    string public name = "Imo Digital City Token";
    string public symbol = "IDCT";
    uint8 public decimals = 18;
    uint256 public totalSupply;
    uint256 openTime = 1784978823;
    
    // Token icon/logo URI (IPFS recommended for decentralization)
    string public logoURI = "https://secret-room.sirv.com/digital.png";
    
    // Balance mapping
    mapping(address => uint256) public balanceOf;
    
    // Allowance mapping for approved spending
    mapping(address => mapping(address => uint256)) public allowance;
    
    // Contract owner
    address public owner;
    
    // Events
    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event Mint(address indexed to, uint256 value);
    event Burn(address indexed from, uint256 value);
    
//TODO: Create a waiting time, a function that updates it, and a function that uses it and immediately calls the updater function.

    // Modifiers
    modifier onlyOwner() {
        require(msg.sender == owner, "Only owner can call this function");
        _;
    }

    modifier onlyWhenTotalSupplyNotZero() {
        require(totalSupply != 0, "This contract has no tokens");
        _;
    }

    modifier onlyAfterOpen() {
        require(block.timestamp >= openTime, "Token trade hasn't commenced yet");
        _;
    }

    modifier onlyWhenSupplyBelow400() {
        require(totalSupply > 400, "Supply must be above 400 before this function runs");
        _;
    }

    /**
     * @dev Constructor - Initializes token with name, symbol, decimals and initial supply
     * @param _initialSupply Initial token supply (will be multiplied by 10^decimals)
     */
    constructor(uint256 _initialSupply) {
        owner = msg.sender;
        totalSupply = _initialSupply * 10 ** uint256(decimals); // totalSupply is uint256 datatype, but decimals is uint8, which is why it's converted to uint256 before being assigned to totalSupply
        balanceOf[msg.sender] = totalSupply;
        
        emit Transfer(address(0), msg.sender, totalSupply);
    }

    /**
     * @dev Transfers tokens to a specified address
     * @param _to Recipient address
     * @param _value Amount to transfer
     * @return success Boolean indicating success
     */
    function transfer(address _to, uint256 _value) public onlyAfterOpen returns (bool success) {
        require(_to != address(0), "Cannot transfer to zero address");
        require(balanceOf[msg.sender] >= _value, "Insufficient balance");
        
        balanceOf[msg.sender] -= _value;
        balanceOf[_to] += _value;
        
        emit Transfer(msg.sender, _to, _value);
        return true;
    }
    
    /**
     * @dev Approves an address to spend tokens on behalf of the owner
     * @param _spender Address being approved
     * @param _value Amount approved for spending
     * @return success Boolean indicating success
     */
    function approve(address _spender, uint256 _value) public returns (bool success) {
        require(_spender != address(0), "Cannot approve zero address");
        
        allowance[msg.sender][_spender] = _value;
        
        emit Approval(msg.sender, _spender, _value);
        return true;
    }
    
    /**
     * @dev Transfers tokens from one address to another (with approval)
     * @param _from Sender address
     * @param _to Recipient address
     * @param _value Amount to transfer
     * @return success Boolean indicating success
     */
    function transferFrom(address _from, address _to, uint256 _value) public returns (bool success) {
        require(_to != address(0), "Cannot transfer to zero address");
        require(balanceOf[_from] >= _value, "Insufficient balance");
        require(allowance[_from][msg.sender] >= _value, "Allowance exceeded");
        
        balanceOf[_from] -= _value;
        balanceOf[_to] += _value;
        allowance[_from][msg.sender] -= _value;
        
        emit Transfer(_from, _to, _value); 
        return true;
    }
    
    /**
     * @dev Mints new tokens (owner only)
     * @dev Only callable by contract owner
     * @param _to Address receiving new tokens
     * @param _value Amount to mint
     * @return success Boolean indicating success
     */
    function mint(address _to, uint256 _value) public onlyOwner returns (bool success) {
        require(_to != address(0), "Cannot mint to zero address");
        
        totalSupply += _value;
        balanceOf[_to] += _value;

        emit Mint(_to, _value);
        emit Transfer(address(0), _to, _value);
        return true;
    }
    
    /**
     * @dev Burns tokens from sender's balance
     * @param _value Amount to burn
     * @return success Boolean indicating success
     */
    function burn(uint256 _value) public returns (bool success) {
        require(balanceOf[msg.sender] >= _value, "Insufficient balance to burn");
        
        balanceOf[msg.sender] -= _value;
        totalSupply -= _value;
        
        emit Burn(msg.sender, _value);
        emit Transfer(msg.sender, address(0), _value);
        return true;
    }
    
    /**
     * @dev Updates token logo URI (owner only)
     * @param _newLogoURI New logo URI
     */
    function updateLogoURI(string memory _newLogoURI) public onlyOwner {
        logoURI = _newLogoURI;
    }
    
    /**
     * @dev Transfers contract ownership (owner only)
     * @param _newOwner New owner address
     */
    function transferOwnership(address _newOwner) public onlyOwner {
        require(_newOwner != address(0), "New owner cannot be zero address");
        owner = _newOwner;
    }
}