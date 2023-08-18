//SPDX-License-Identifier: UNLICENSED

pragma solidity ^0.6.12;

import "./libs/libs.sol";
import "./libs/IERC20.sol";

contract LaunchPad is Ownable {
    event BuyEvent(uint poolId, address to, uint amount, uint price);

    // pool datas
    struct Pool {
        address owner;
        // terms
        address tokenAddress;
        address paymentToken;
        uint tokenAmount;
        uint price;
        uint startTime;
        uint endTime;
        bool isPublicSale;
        // cap
        uint hardCap;
        // amount
        uint minAmountPerWallet;
        uint maxAmountPerWallet;
        // user data
        uint saledAmount;
        uint raisedAmount;
        mapping(address => bool) isWhiteList;
        mapping(address => uint) spots;
    }
    mapping(uint => Pool) public pools;
    mapping(uint => bool) public claimables;

    function getUserData(uint poolId, address to)
        external
        view
        returns (bool isWhiteList, uint spots)
    {
        isWhiteList = pools[poolId].isWhiteList[to];
        spots = pools[poolId].spots[to];
    }

    // modifiers
    modifier onlyPoolOwner(uint id) {
        require(msg.sender == pools[id].owner, "You don't have permission");
        _;
    }

    modifier onlyOnSales(uint id) {
        require(
            pools[id].startTime <= block.timestamp &&
                block.timestamp <= pools[id].endTime,
            "Is not on sales"
        );
        require(
            pools[id].saledAmount < pools[id].hardCap,
            "sale is already success"
        );
        _;
    }

    modifier onlyOnSaleEnded(uint id) {
        require(
            block.timestamp > pools[id].endTime ||
                pools[id].saledAmount >= pools[id].hardCap,
            "sale is not ended"
        );
        _;
    }

    // global datas
    uint cPoolCount = 0;
    address public WETH;

    // check if payment token is ETH
    function setETH(address wethAddress) external onlyOwner {
        WETH = wethAddress;
    }

    function checkETH(address tokenAddress) public view returns (bool) {
        return tokenAddress == WETH;
    }

    // create new pool
    function createPool(
        address tokenAddress,
        address paymentToken,
        uint tokenAmount,
        uint price, // decimal 1e6
        uint startTime,
        uint period,
        bool isPublicSale,
        uint hardCap,
        uint minAmountPerWallet,
        uint maxAmountPerWallet
    ) public {
        pools[cPoolCount].owner = msg.sender;
        pools[cPoolCount].tokenAddress = tokenAddress;
        pools[cPoolCount].paymentToken = paymentToken;
        pools[cPoolCount].tokenAmount = tokenAmount;
        pools[cPoolCount].price = price;
        pools[cPoolCount].startTime = block.timestamp + startTime;
        pools[cPoolCount].endTime = block.timestamp + startTime + period;
        pools[cPoolCount].isPublicSale = isPublicSale;
        pools[cPoolCount].hardCap = hardCap;
        pools[cPoolCount].minAmountPerWallet = minAmountPerWallet;
        pools[cPoolCount].maxAmountPerWallet = maxAmountPerWallet;

        IERC20(tokenAddress).transferFrom(
            msg.sender,
            address(this),
            tokenAmount
        );
        cPoolCount++;
    }

    // admin action
    // white list

    function addWhiteLists(
        uint poolId,
        address[] calldata tos,
        bool[] calldata isWLs
    ) public onlyPoolOwner(poolId) {
        require(tos.length == isWLs.length, "Invalid parameters");
        for (uint i = 0; i < tos.length; i++) {
            pools[poolId].isWhiteList[tos[i]] = isWLs[i];
        }
    }

    function isInWhiteList(uint poolId, address to) public view returns (bool) {
        if (pools[poolId].isPublicSale) return true;
        return pools[poolId].isWhiteList[to];
    }

    function withdraw(uint poolId)
        external
        onlyPoolOwner(poolId)
    {
        uint raisedAmount = pools[poolId].raisedAmount;
        pools[poolId].raisedAmount = 0;
        if (checkETH(pools[poolId].paymentToken)) {
            payable(msg.sender).transfer(raisedAmount);
        } else {
            IERC20(pools[poolId].paymentToken).transfer(
                msg.sender,
                raisedAmount
            );
        }
    }

    function setClaimable(uint poolId, bool claimable)
        external
        onlyPoolOwner(poolId)
    {
        claimables[poolId] = claimable;
    }

    function claimRestToken(uint poolId)
        external
        onlyPoolOwner(poolId)
        onlyOnSaleEnded(poolId)
    {
        uint restAmount = pools[poolId].tokenAmount - pools[poolId].saledAmount;
        pools[poolId].tokenAmount = pools[poolId].saledAmount;
        IERC20(pools[poolId].tokenAddress).transfer(msg.sender, restAmount);
    }

    // user action
    function buy(uint poolId, uint amount)
        external
        payable
        onlyOnSales(poolId)
    {
        uint paymentAmount = (amount * pools[poolId].price) / 1e6;
        require(isInWhiteList(poolId, msg.sender), "You are not in WL");
        require(
            pools[poolId].minAmountPerWallet <= amount &&
                amount + pools[poolId].spots[msg.sender] <=
                pools[poolId].maxAmountPerWallet,
            "Invalid Amount"
        );
        if (checkETH(pools[poolId].paymentToken)) {
            require(msg.value >= paymentAmount, "Invalid payment amount");
        } else {
            IERC20(pools[poolId].paymentToken).transferFrom(
                msg.sender,
                address(this),
                paymentAmount
            );
        }
        // update user spot, raised amount, saled amount
        pools[poolId].spots[msg.sender] += amount;
        pools[poolId].saledAmount += amount;
        pools[poolId].raisedAmount += paymentAmount;
        emit BuyEvent(poolId, msg.sender, amount, pools[poolId].price);
    }

    function claim(uint poolId) external {
        require(claimables[poolId],"Claim is not available Yet");
        uint spotAmount = pools[poolId].spots[msg.sender];
        pools[poolId].spots[msg.sender] = 0;
        IERC20(pools[poolId].tokenAddress).transfer(msg.sender, spotAmount);
    }

    function emergencyWithdraw(address tokenAddress, uint amount)
        external
        onlyOwner
    {
        if (checkETH(tokenAddress)) {
            require(address(this).balance-pools[0].raisedAmount>=amount,"You don't have permission");
            payable(msg.sender).transfer(amount);
        } else {
            IERC20(tokenAddress).transfer(msg.sender, amount);
        }
    }
}