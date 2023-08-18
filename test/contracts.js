const { expect } = require("chai");
const { parseUnits, formatUnits } = require("ethers/lib/utils");
const { ethers, network } = require("hardhat");
const { saveFiles, toBigNum } = require("./utils");

var initialAddresses = {
    exchangeRouter: "",
    exchangeFactory: "",
    wETH: "",
    usdt: ""
}

var exchangeRouter, exchangeFactory, wETH, usdt;

var yieldBase, yieldStaking, launchpad;
var owner, userWallet, isTest = true;

describe("Create UserWallet", function () {
    it("Create account", async function () {
        [owner] = await ethers.getSigners();
        console.log(owner.address);

        userWallet = ethers.Wallet.createRandom();
        userWallet = userWallet.connect(ethers.provider);
        if (false) {
            var tx = await owner.sendTransaction({
                to: userWallet.address,
                value: ethers.utils.parseUnits("100", 18)
            });
            await tx.wait();
        }
    });
});

describe("Exchange deploy and deploy", function () {

    it("Factory deploy", async function () {
        const Factory = await ethers.getContractFactory("DEXFactory");
        if (isTest) {
            exchangeFactory = await Factory.deploy(owner.address, { gasPrice: toBigNum(2, 9) });
            await exchangeFactory.deployed();
        } else {
            exchangeFactory = Factory.attach(initialAddresses.exchangeFactory)
        }
        console.log(await exchangeFactory.INIT_CODE_PAIR_HASH())
        console.log(exchangeFactory.address);
    });

    it("WETH deploy", async function () {
        const WETH = await ethers.getContractFactory("WETH");
        if (isTest) {
            wETH = await WETH.deploy({ gasPrice: toBigNum(2, 9) });
            await wETH.deployed();
        } else {
            wETH = WETH.attach(initialAddresses.wETH)
        }
        console.log(wETH.address);
    });

    it("Router deploy", async function () {
        const Router = await ethers.getContractFactory("DEXRouter");
        if (isTest) {
            exchangeRouter = await Router.deploy(exchangeFactory.address, wETH.address, { gasPrice: toBigNum(2, 9) });
            await exchangeRouter.deployed();
        } else {
            exchangeRouter = Router.attach(initialAddresses.exchangeRouter)
        }
        console.log(exchangeRouter.address);
    });

});

describe("Token contract deploy", function () {
    it("token Deployment", async function () {
        const Factory = await ethers.getContractFactory("YieldBase");
        yieldBase = await Factory.deploy(exchangeRouter.address, { gasPrice: toBigNum(2, 9) });
        await yieldBase.deployed();
        //set paircontract
        var pairAddress = await yieldBase.DexPair();
        console.log("pairAddress", pairAddress);
    });
    it("set FeeAddresses", async function () {
        var tx = await yieldBase.setFeeAddresses(
            process.env.MARKETINGADDRESS, //0.5%
            process.env.GAMINGADDRESS,
            process.env.GAMINGADDRESS, { gasPrice: toBigNum(2, 9) }
        );
        await tx.wait();
    })
});

describe("usdt deployment", function () {
    it("usdt Deployment", async function () {
        const Factory = await ethers.getContractFactory("ERC20");
        if (isTest) {
            usdt = await Factory.deploy("Test USDT", "USDT", { gasPrice: toBigNum(2, 9) });
            await usdt.deployed();
        } else {
            usdt = Factory.attach(initialAddresses.usdt)
        }
    });
});

describe("staking contract deploy", function () {
    it("staking contract Deployment", async function () {
        const Factory = await ethers.getContractFactory("YieldStaking");
        yieldStaking = await Factory.deploy(yieldBase.address, wETH.address, usdt.address, { gasPrice: toBigNum(2, 9) });
        await yieldStaking.deployed();
    });
    it("initial config", async function () {
        var tx = await yieldStaking.setInitialAddresses(exchangeRouter.address, process.env.MARKETINGADDRESS, { gasPrice: toBigNum(2, 9) });
        await tx.wait();
    });
});

describe("launchpad contract deploy", function () {
    it("launchpad contract Deployment", async function () {
        const Factory = await ethers.getContractFactory("LaunchPad");
        launchpad = await Factory.deploy({ gasPrice: toBigNum(2, 9) });
        await launchpad.deployed();
        var tx = await launchpad.setETH(
            wETH.address, { gasPrice: toBigNum(2, 9) }
        );
        await tx.wait();
    });

    if (isTest)
        it("initial config", async function () {
            var poolData = {
                tokenAddress: yieldBase.address,
                paymentToken: wETH.address, // eth
                tokenAmount: parseUnits(String(15e5)), // 135
                price: 90, // 0.00009 eth = 0.135$ //
                startTime: 300, // 5 minute
                period: 3600 * 24, // 24 hour
                isPublicSale: true,
                hardCap: parseUnits(String(15e5)), // 135 ETH
                minAmountPerWallet: parseUnits(String(300)), // 5e2/0.045 eth 1/0.00009
                maxAmountPerWallet: parseUnits(String(4500)) // 0.4 eth
            }

            var tx = await yieldBase.approve(launchpad.address, toBigNum(1e10), { gasPrice: toBigNum(2, 9) })
            await tx.wait();

            var tx = await launchpad.createPool(
                poolData.tokenAddress,
                poolData.paymentToken,
                poolData.tokenAmount,
                poolData.price,
                poolData.startTime,
                poolData.period,
                poolData.isPublicSale,
                poolData.hardCap,
                poolData.minAmountPerWallet,
                poolData.maxAmountPerWallet, { gasPrice: toBigNum(2, 9) }
            );
            await tx.wait();
        });

});

if (isTest) {
    describe("add liquidity", function () {

        it("Add Liquidity yieldBase-ETH", async function () {
            var tx = await yieldBase.approve(exchangeRouter.address, parseUnits("1000000", 18), { gasPrice: toBigNum(2, 9) });
            await tx.wait();

            tx = await exchangeRouter.addLiquidityETH(
                yieldBase.address,
                parseUnits("100000", 18),
                0,
                0,
                owner.address,
                "111111111111111111111",
                { value: parseUnits("0.01", 18), gasPrice: toBigNum(2, 9) }
            );
            await tx.wait();

        });

        it("Add Liquidity yieldBase- usdt", async function () {
            var tx = await usdt.approve(exchangeRouter.address, parseUnits("1000000", 18), { gasPrice: toBigNum(2, 9) });
            await tx.wait();
            var tx = await yieldBase.approve(exchangeRouter.address, parseUnits("1000000", 18), { gasPrice: toBigNum(2, 9) });
            await tx.wait();

            tx = await exchangeRouter.addLiquidity(
                usdt.address,
                yieldBase.address,
                parseUnits("100000", 18),
                parseUnits("100000", 18),
                0,
                0,
                owner.address,
                "111111111111111111111",
                { gasPrice: toBigNum(2, 9) }
            );
            await tx.wait();
        });

    })
}
if (false) {
    describe("Token test", function () {

        it("transfer test", async function () {
            var tx = await yieldBase.transfer(userWallet.address, parseUnits("1", 18));
            await tx.wait();
        });
        for (var i = 0; i < 2; i++) {
            it("eth-token test", async function () {
                var swapAmount = parseUnits("1");
                var tx = await (exchangeRouter.connect(userWallet)).swapExactETHForTokensSupportingFeeOnTransferTokens(
                    0,
                    [wETH.address, yieldBase.address],
                    userWallet.address,
                    "99000000000000000",
                    { value: swapAmount }
                )
                await tx.wait()
            });

            it("token-eth test", async function () {

                var swapAmount = (await yieldBase.balanceOf(userWallet.address)).div(2);
                console.log("balance", formatUnits(swapAmount));
                var tx = await (yieldBase.connect(userWallet)).approve(exchangeRouter.address, swapAmount);
                await tx.wait();
                tx = await (exchangeRouter.connect(userWallet)).swapExactTokensForETHSupportingFeeOnTransferTokens(
                    swapAmount,
                    0,
                    [yieldBase.address, wETH.address],
                    userWallet.address,
                    "99000000000000000"
                )
                await tx.wait()
            });
            it("transfer test", async function () {
                var tx = await yieldBase.connect(userWallet).transfer(owner.address, parseUnits("1", 18));
                await tx.wait();
            });
        }
    });

    describe("staking test", function () {

        it("add reward and approve", async function () {
            var tx = await yieldBase.transfer(yieldStaking.address, parseUnits("1000", 18));
            await tx.wait();
            var tx = await yieldBase.approve(yieldStaking.address, parseUnits("1000000", 18));
            await tx.wait();
        });
        it("staking test", async function () {
            var tx = await yieldStaking.stake(parseUnits("1000", 18), userWallet.address);
            await tx.wait();
        });
        it("get stats", async function () {
            var [reward1, reward2] = await yieldStaking.checkReward(owner.address);
            var [refReward1, refReward2] = await yieldStaking.checkReward(userWallet.address);
            var apy = await yieldStaking.APY();
            console.log("reward1", formatUnits(reward1), "reward1", formatUnits(reward2), "apy", formatUnits(apy, 0));
            console.log("refReward1", formatUnits(refReward1), "refReward2", formatUnits(refReward2));
        });
        it("add time", async () => {
            await network.provider.send("evm_increaseTime", [3600 * 24]);
            await network.provider.send("evm_mine");
        })
        it("get stats", async function () {
            var [reward1, reward2] = await yieldStaking.checkReward(owner.address);
            var [refReward1, refReward2] = await yieldStaking.checkReward(userWallet.address);
            var apy = await yieldStaking.APY();
            console.log("reward1", formatUnits(reward1), "reward1", formatUnits(reward2), "apy", formatUnits(apy, 0));
            console.log("refReward1", formatUnits(refReward1), "refReward2", formatUnits(refReward2));
        });
        it("claim reward", async function () {
            var usdtBalance1 = await usdt.balanceOf(owner.address)

            // claim reward
            var tx = await yieldStaking.claimRewards();
            var res = await tx.wait();
            console.log("gas", formatUnits((res.gasUsed).mul(res.effectiveGasPrice)));

            var wethBalance = await wETH.balanceOf(owner.address);
            var usdtBalance2 = await usdt.balanceOf(owner.address)

            console.log("eth reward", formatUnits(wethBalance), "usdt reward", formatUnits(usdtBalance2.sub(usdtBalance1)));
        });
    });
}

if (isTest)
    describe("Save contracts", function () {
        it("save abis", async function () {
            const abis = {
                yieldBase: artifacts.readArtifactSync("YieldBase").abi,
                yieldStaking: artifacts.readArtifactSync("YieldStaking").abi,
                launchpad: artifacts.readArtifactSync("LaunchPad").abi,
                ERC20: artifacts.readArtifactSync("ERC20").abi
            };
            await saveFiles("abis.json", JSON.stringify(abis, undefined, 4));
        });
        it("save addresses", async function () {
            const addresses = {
                yieldBase: yieldBase.address,
                yieldStaking: yieldStaking.address,
                launchpad: launchpad.address
            };
            await saveFiles(
                "addresses.json",
                JSON.stringify(addresses, undefined, 4)
            );
        });
    });