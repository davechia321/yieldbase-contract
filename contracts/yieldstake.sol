pragma solidity ^0.6.12;

import "./libs/IExchange.sol";
import "./libs/libs.sol";
import "./libs/IERC20.sol";

interface FeeIERC20 is IERC20 {
    function getTotalSellFee() external view returns (uint);
}

// each staking instance mapping to each pool
contract YieldStaking is Ownable {
    using SafeMath for uint256;
    event Stake(address staker, uint256 amount);
    event Reward(address staker, uint256 amount_1, uint256 amount_2);
    event Withdraw(address staker, uint256 amount);
    //staker inform
    struct Staker {
        uint referal;
        uint256 stakingAmount; // staking token amount
        uint256 lastUpdateTime; // last amount updatetime
        uint256 lastStakeUpdateTime; // last Stake updatetime
        uint256 stake; // stake amount
        uint256 rewards_1; // stake amount
        uint256 rewards_2; // stake amount
    }
    //stakeToken is
    address public rewardTokenAddress_1;
    address public rewardTokenAddress_2;
    address public stakeTokenAddress; //specify farming token when contract created

    address public marketingAddress;

    uint256 public totalStakingAmount; // total staking token amount
    uint256 public lastUpdateTime; // total stake amount and reward update time
    uint256 public totalStake; // total stake amount

    uint256 public stakerNum;

    IPancakeSwapRouter public PancakeSwapRouter;

    mapping(address => Staker) public stakers;

    // constants
    uint public rewardLockingTime = 16 hours; // 16 hours

    constructor(
        address _stakeTokenAddress,
        address _rewardTokenAddress_1,
        address _rewardTokenAddress_2
    ) public {
        rewardTokenAddress_1 = _rewardTokenAddress_1;
        rewardTokenAddress_2 = _rewardTokenAddress_2;
        stakeTokenAddress = _stakeTokenAddress;
        lastUpdateTime = block.timestamp;
    }

    /* ----------------- total counts ----------------- */

    function countTotalStake() public view returns (uint256 _totalStake) {
        _totalStake =
            totalStake +
            totalStakingAmount.mul((block.timestamp).sub(lastUpdateTime));
    }

    function countTotalReward()
        public
        view
        returns (uint256 _totalReward_1, uint256 _totalReward_2)
    {
        _totalReward_1 = IERC20(rewardTokenAddress_1).balanceOf(address(this));
        _totalReward_2 = IERC20(rewardTokenAddress_2).balanceOf(address(this));
    }

    function updateTotalStake() internal {
        (uint256 _rewardableAmount_1, ) = getRewardableAmount();
        if (_rewardableAmount_1 > 1e1 * 1e18) {
            swapTokenForReward();
        }

        totalStake = countTotalStake();
        lastUpdateTime = block.timestamp;
    }

    function APY() external view returns (uint) {
        uint256 _totalStake = countTotalStake();
        if (_totalStake == 0) return 0;
        (uint256 _reward1, uint256 _reward2) = countTotalReward();

        uint256 rewardable1;
        uint256 rewardable2;
        if (_reward1 > 1e17 && _reward2 > 1e17) {
            address[] memory path_1 = new address[](2);
            address[] memory path_2 = new address[](2);
            path_1[0] = stakeTokenAddress;
            path_1[1] = rewardTokenAddress_1;
            path_2[0] = stakeTokenAddress;
            path_2[1] = rewardTokenAddress_2;

            uint256[] memory d1 = PancakeSwapRouter.getAmountsIn(
                _reward1,
                path_1
            );
            uint256[] memory d2 = PancakeSwapRouter.getAmountsIn(
                _reward2,
                path_2
            );

            rewardable1 = d1[0];
            rewardable2 = d2[1];
        }

        uint256 _totalReward = rewardable1 +
            rewardable2 +
            IERC20(stakeTokenAddress).balanceOf(address(this)) -
            totalStakingAmount;

        return (_totalReward * 1000000 * 365 days) / _totalStake;
    }

    /* ----------------- personal counts ----------------- */

    function getStakeInfo(
        address stakerAddress
    )
        public
        view
        returns (
            uint256 _total,
            uint256 _staking,
            uint256 _rewardable_1,
            uint256 _rewardable_2,
            uint256 _rewards_1,
            uint256 _rewards_2
        )
    {
        _total = totalStakingAmount;
        _staking = stakers[stakerAddress].stakingAmount;
        (_rewardable_1, _rewardable_2) = countReward(stakerAddress);
        _rewards_1 = stakers[stakerAddress].rewards_1;
        _rewards_2 = stakers[stakerAddress].rewards_2;
    }

    function countStake(
        address stakerAddress
    ) public view returns (uint256 _stake) {
        Staker memory _staker = stakers[stakerAddress];
        if (_staker.lastUpdateTime == 0) return 0;
        _stake =
            _staker.stake +
            ((block.timestamp).sub(_staker.lastUpdateTime)).mul(
                _staker.stakingAmount
            );
    }

    function countReward(
        address stakerAddress
    ) public view returns (uint256 _reward_1, uint256 _reward_2) {
        uint256 _totalStake = countTotalStake();
        (uint256 _totalReward1, uint256 _totalReward2) = countTotalReward();
        uint256 stake = countStake(stakerAddress);
        _reward_1 = _totalStake == 0
            ? 0
            : _totalReward1.mul(stake).div(_totalStake);
        _reward_2 = _totalStake == 0
            ? 0
            : _totalReward2.mul(stake).div(_totalStake);
    }

    function countFee(
        address stakerAddress
    ) public view returns (uint256 _fee) {
        if (
            block.timestamp.sub(stakers[stakerAddress].lastStakeUpdateTime) <
            7 days
        ) {
            _fee = 150;
        } else _fee = 0;
    }

    function checkReward(
        address stakerAddress
    ) public view returns (uint256 _reward_1, uint256 _reward_2) {
        uint256 _totalStake = countTotalStake();
        (uint256 _totalReward1, uint256 _totalReward2) = countTotalReward();

        (uint tokenAmount_1, uint tokenAmount_2) = getRewardableAmount();

        uint sellFee = (FeeIERC20(stakeTokenAddress).getTotalSellFee() * 85) /
            110;
        tokenAmount_1 = tokenAmount_1.mul(1000 - sellFee).div(1000);
        tokenAmount_2 = tokenAmount_2.mul(1000 - sellFee).div(1000);
        if (tokenAmount_1 > 1e17 && tokenAmount_2 > 1e17) {
            address[] memory path_1 = new address[](2);
            address[] memory path_2 = new address[](2);
            path_1[0] = stakeTokenAddress;
            path_1[1] = rewardTokenAddress_1;
            path_2[0] = stakeTokenAddress;
            path_2[1] = rewardTokenAddress_2;

            uint[] memory d1 = PancakeSwapRouter.getAmountsOut(
                tokenAmount_1,
                path_1
            );

            uint[] memory d2 = PancakeSwapRouter.getAmountsOut(
                tokenAmount_2,
                path_2
            );

            _totalReward1 = _totalReward1 + d1[0];
            _totalReward2 = _totalReward2 + d2[0];
        }

        uint256 stake = countStake(stakerAddress) +
            stakers[stakerAddress].referal;
        _reward_1 = _totalStake == 0
            ? 0
            : _totalReward1.mul(stake).div(_totalStake);
        _reward_2 = _totalStake == 0
            ? 0
            : _totalReward2.mul(stake).div(_totalStake);
    }

    /* ----------------- actions ----------------- */

    function stake(uint256 amount, address referrar) external {
        address stakerAddress = msg.sender;
        if (stakers[stakerAddress].lastUpdateTime == 0) stakerNum++;

        stakers[stakerAddress].stake = countStake(stakerAddress);

        stakers[stakerAddress].stakingAmount += amount.mul(990).div(1000);
        stakers[stakerAddress].lastUpdateTime = block.timestamp;
        stakers[stakerAddress].lastStakeUpdateTime = block.timestamp;

        if (referrar != address(0) && referrar != stakerAddress) {
            uint referalReward = amount * 1 days;
            stakers[referrar].referal += referalReward;
            totalStake += referalReward;
        }

        updateTotalStake();

        IERC20(stakeTokenAddress).transferFrom(
            stakerAddress,
            address(this),
            amount.mul(995).div(1000)
        );

        IERC20(stakeTokenAddress).transferFrom(
            stakerAddress,
            marketingAddress,
            amount.mul(5).div(1000)
        );

        totalStakingAmount = totalStakingAmount + amount.mul(995).div(1000);
        emit Stake(stakerAddress, amount);
    }

    function unstaking() external {
        address stakerAddress = msg.sender;
        uint256 amount = stakers[stakerAddress].stakingAmount;
        require(0 <= amount, "staking : amount over stakeAmount");
        uint256 withdrawFee = countFee(stakerAddress);

        stakers[stakerAddress].stake = countStake(stakerAddress);
        stakers[stakerAddress].stakingAmount -= amount;
        stakers[stakerAddress].lastUpdateTime = block.timestamp;
        stakers[stakerAddress].lastStakeUpdateTime = block.timestamp;

        updateTotalStake();
        totalStakingAmount = totalStakingAmount - amount;

        if (withdrawFee > 0) {
            IERC20(stakeTokenAddress).burn(amount.mul(40).div(1000));

            IERC20(stakeTokenAddress).transfer(
                marketingAddress,
                amount.mul(50).div(1000)
            );
        }

        IERC20(stakeTokenAddress).transfer(
            stakerAddress,
            amount.mul(1000 - withdrawFee).div(1000)
        );
        emit Withdraw(stakerAddress, amount);
    }

    function claimRewards() external {
        address stakerAddress = msg.sender;

        updateTotalStake();
        uint256 _stake = countStake(stakerAddress) +
            stakers[stakerAddress].referal;
        (uint256 _reward_1, uint256 _reward_2) = countReward(stakerAddress);

        require(_reward_1 > 0, "staking : reward amount is 0");
        require(
            block.timestamp - stakers[stakerAddress].lastUpdateTime >=
                rewardLockingTime,
            "You can only claim once every 16 hours"
        );
        IERC20 rewardToken_1 = IERC20(rewardTokenAddress_1);
        IERC20 rewardToken_2 = IERC20(rewardTokenAddress_2);

        rewardToken_1.transfer(stakerAddress, _reward_1);
        rewardToken_2.transfer(stakerAddress, _reward_2);

        stakers[stakerAddress].rewards_1 += _reward_1;
        stakers[stakerAddress].rewards_2 += _reward_2;
        totalStake -= _stake;

        stakers[stakerAddress].stake = 0;
        stakers[stakerAddress].referal = 0;
        stakers[stakerAddress].lastUpdateTime = block.timestamp;

        emit Reward(stakerAddress, _reward_1, _reward_2);
    }

    /* ----------------- swap for token ----------------- */

    function setInitialAddresses(
        address _RouterAddress,
        address _marketingAddress
    ) external onlyOwner {
        marketingAddress = _marketingAddress;
        IPancakeSwapRouter _PancakeSwapRouter = IPancakeSwapRouter(
            _RouterAddress
        );
        PancakeSwapRouter = _PancakeSwapRouter;
    }

    function getRewardableAmount()
        public
        view
        returns (uint256 _rewardableAmount_1, uint256 _rewardableAmount_2)
    {
        uint rewardable = IERC20(stakeTokenAddress).balanceOf(address(this)) -
            totalStakingAmount;
        _rewardableAmount_1 = rewardable / 2;
        _rewardableAmount_2 = rewardable / 2;
    }

    function swapTokenForReward() public {
        (
            uint256 _rewardableAmount_1,
            uint256 _rewardableAmount_2
        ) = getRewardableAmount();
        swapTokensForRewardToken(_rewardableAmount_1, _rewardableAmount_2);
    }

    function swapTokensForRewardToken(
        uint256 tokenAmount_1,
        uint256 tokenAmount_2
    ) internal {
        address[] memory path_1 = new address[](2);
        address[] memory path_2 = new address[](2);
        path_1[0] = stakeTokenAddress;
        path_1[1] = rewardTokenAddress_1;
        path_2[0] = stakeTokenAddress;
        path_2[1] = rewardTokenAddress_2;

        IERC20(stakeTokenAddress).approve(
            address(PancakeSwapRouter),
            tokenAmount_1 + tokenAmount_2
        );

        // make the swap

        PancakeSwapRouter.swapExactTokensForTokensSupportingFeeOnTransferTokens(
                tokenAmount_1,
                0, // accept any amount of usdt
                path_1,
                address(this),
                block.timestamp
            );

        PancakeSwapRouter.swapExactTokensForTokensSupportingFeeOnTransferTokens(
                tokenAmount_2,
                0, // accept any amount of usdt
                path_2,
                address(this),
                block.timestamp
            );
    }
}
