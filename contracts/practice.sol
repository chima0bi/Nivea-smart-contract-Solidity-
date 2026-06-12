// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";

contract practice {
    int public x = 20;
    struct Product {
        string name;
        int price;
    }

    Product public cream = Product({price: 99, name: "cream"});

    string[5] public names = ["hh", "jjjj"]; //using arrays.
    function assignName(uint8 index, string memory newName) public {
        names[index] = newName;
    }

}