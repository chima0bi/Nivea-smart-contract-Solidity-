// SPDX-License-Identifier: MIT
pragma solidity ^0.8.34;

contract Arithmetic {
    // State variables 
    int256 public lastResult;        
    // Events 
    event Calculated(string operation, int256 a, int256 b, int256 result);
    //  Addition 
    function  add(int256 a, int256 b) public  returns(int256 c) {
            c =  a + b;
            lastResult = c;
            emit Calculated("addition", a, b, c);
            return c;
    }
    function subtract(int256 a, int256 b) public  returns(int256 c) {
        if(a>b) {
            c = a - b;
            lastResult = c;
            emit Calculated("subtraction", a, b, c);
            return c;
        }
        if(b>a) {
            c =  b - a;
            return c;
        }
    }
    function multiply(int256 a, int256 b) public  returns(int256 c) {
        c = a * b;
        lastResult = c;
        emit Calculated("multiplication", a, b, c);
        return c;
    }
    function divide(int256 a, int256 b) public returns(int256 c) {
        c = a/b;
        lastResult = c;
        emit Calculated("division", a, b, c);
        return c;
    }
    function modulus(int256 a, int256 b) public returns(int256 c) {
        require(a>b, "A must be bigger than B to find A%B");
        c = a%b;
        lastResult = c;
        emit Calculated("modulus", a, b, c);
        return c;
    }function exponent(int256 a, uint256 b) public returns(int256 c) {
        require(a!=0 && b!=0, "Zero exponent of zero is beyond bounds, pls be realistic");
        c = a**b;
        lastResult = c;
        emit Calculated("division", a, int256(b), c); 
        return c;
    }
}


// contract Arithmetic {
// // ── State variables ──────────────────────────────
// uint256 public lastResult;
// // ── Events ───────────────────────────────────────
// event Calculated(string operation, uint256 a, uint256 b, uint256 result);
// // ── Addition ─────────────────────────────────────
// function add(uint256 a, uint256 b)
// public
// returns (uint256 result)
// {
// result = a + b; // overflow safe in ^0.8
// lastResult = result;
// emit Calculated("add", a, b, result);
// }
// // ── Subtraction ──────────────────────────────────
// function subtract(uint256 a, uint256 b)
// public
// returns (uint256 result)
// {
// require(a >= b, "Underflow: a must be >= b");
// result = a - b;
// lastResult = result;
// emit Calculated("subtract", a, b, result);
// }
// // ── Multiplication ───────────────────────────────
// function multiply(uint256 a, uint256 b)
// public
// returns (uint256 result)
// {
// result = a * b; // overflow safe in ^0.8
// lastResult = result;
// emit Calculated("multiply", a, b, result);
// }
// // ── Division ─────────────────────────────────────
// function divide(uint256 a, uint256 b)
// public
// returns (uint256 result)
// {
// require(b > 0, "Division by zero not allowed");
// result = a / b; // integer division (no decimals)
// lastResult = result;
// emit Calculated("divide", a, b, result);
// }
// }