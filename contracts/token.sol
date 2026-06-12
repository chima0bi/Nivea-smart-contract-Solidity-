// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract NewTokenLaunch {
    string public name = "BYTECOIN";
    string public symbol = "BYC";
    enum State {queued, verifying, launched, listed}
    uint256 public constant maxSupply = 10_000_000;
    uint256 public initialSupply;
    State public launchState;
    address public owner;
    mapping(address => uint256) bals;
    uint public launchTime;

    constructor(uint256 _initialSupply) {
        initialSupply = _initialSupply;
        launchState = State.launched;
        owner = msg.sender;
        bals[owner] = initialSupply;
        launchTime = block.timestamp;
    }

    function activate() public {  
        launchState = State.listed;
    }
    function send(uint256 amt) public {
        bals[msg.sender] += amt;
    }
    function getBal(address account) public view returns(uint256) {
        return bals[account];
    } 
    function isListed() public view returns(bool) {
        return launchState == State.listed;
    }
    struct Person {
        uint _id;
        string _firstname;
        string _lastname;
    }
    mapping(uint256 => Person) people;
    // mapping(Person => uint256 qtyHeld) holders;

    uint256 public peopleCount = 0;

    function addPerson(
        string memory _firstName,
        string memory _lastName
    ) public returns(bool) {
        peopleCount += 1;
        people[peopleCount] = Person(peopleCount, _firstName, _lastName);
        return true;
    }
}



// pragma solidity ^0.8.20;

// contract StarToken {

//     // Token details
//     string public name = "Star Token";
//     string public symbol = "STAR";
//     uint8 public decimals = 18;

//     // Total token supply
//     uint256 public totalSupply;

//     // Owner of contract
//     address public owner;

//     // Stores balances
//     mapping(address => uint256) public balanceOf;

//     // Stores allowances
//     mapping(address => mapping(address => uint256)) public allowance;

//     // Events
//     event Transfer(
//         address indexed from,
//         address indexed to,
//         uint256 value
//     );

//     event Approval(
//         address indexed owner,
//         address indexed spender,
//         uint256 value
//     );

//     // Constructor runs once during deployment
//     constructor(uint256 initialSupply) {

//         owner = msg.sender;

//         // Convert to 18 decimal format
//         totalSupply = initialSupply * (10 ** decimals);

//         // Give all tokens to deployer
//         balanceOf[msg.sender] = totalSupply;

//         // Emit transfer from zero address
//         emit Transfer(address(0), msg.sender, totalSupply);
//     }

//     // Transfer tokens
//     function transfer(address to, uint256 value) public returns (bool) {

//         require(balanceOf[msg.sender] >= value, "Insufficient balance");

//         balanceOf[msg.sender] -= value;
//         balanceOf[to] += value;

//         emit Transfer(msg.sender, to, value);

//         return true;
//     }

//     // Approve another wallet to spend tokens
//     function approve(address spender, uint256 value)
//         public
//         returns (bool)
//     {

//         allowance[msg.sender][spender] = value;

//         emit Approval(msg.sender, spender, value);

//         return true;
//     }

//     // Transfer from approved wallet
//     function transferFrom(
//         address from,
//         address to,
//         uint256 value
//     )
//         public
//         returns (bool)
//     {

//         require(balanceOf[from] >= value, "Insufficient balance");

//         require(
//             allowance[from][msg.sender] >= value,
//             "Allowance exceeded"
//         );

//         balanceOf[from] -= value;
//         balanceOf[to] += value;

//         allowance[from][msg.sender] -= value;

//         emit Transfer(from, to, value);

//         return true;
//     }
// }