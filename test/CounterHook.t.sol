// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.26;

import {Test} from "forge-std/Test.sol";
import {CounterHook} from "../src/CounterHook.sol";

import {Deployers} from "@uniswap/v4-core/test/utils/Deployers.sol";
import {PoolSwapTest} from "@uniswap/v4-core/src/test/PoolSwapTest.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {LiquidityAmounts} from "@uniswap/v4-core/test/utils/LiquidityAmounts.sol";
import {SwapParams, ModifyLiquidityParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {Currency} from "v4-core/types/Currency.sol";
import {MockERC20} from "solmate/src/test/utils/mocks/MockERC20.sol";

contract CounterTest is Test, Deployers {
    CounterHook hook;
    Currency ethCurrency = Currency.wrap(address(0));
    Currency tokenCurrency;

    MockERC20 token;

    function setUp() public {
        deployFreshManagerAndRouters();

        uint160 flags = uint160(Hooks.AFTER_SWAP_FLAG);
        deployCodeTo("CounterHook.sol", abi.encode(manager), address(flags));
        hook = CounterHook(address(flags));

        token = new MockERC20("TOKEN", "TKN", 18);
        token.mint(address(this), 1000 ether);

        token.approve(address(modifyLiquidityRouter), type(uint256).max);
        token.approve(address(swapRouter), type(uint256).max);

        tokenCurrency = Currency.wrap(address(token));

        (key,) = initPool(
            ethCurrency,
            tokenCurrency,
            hook,
            3000,
            SQRT_PRICE_1_1
        );

        uint160 sqrtPriceAtTickLower = TickMath.getSqrtPriceAtTick(-60);
        uint160 sqrtPriceAtTickUpper = TickMath.getSqrtPriceAtTick(60);

        uint256 ethToAdd = 0.003 ether;
        uint128 liquidityDelta = LiquidityAmounts.getLiquidityForAmount0(
            SQRT_PRICE_1_1,
            sqrtPriceAtTickUpper,
            ethToAdd
        );

        modifyLiquidityRouter.modifyLiquidity{value: ethToAdd}(
            key,
            ModifyLiquidityParams({
                tickLower: -60,
                tickUpper: 60,
                liquidityDelta: int256(uint256(liquidityDelta)),
                salt: bytes32(0)
            }),
            ZERO_BYTES
        );
    }

    function test_IncrementOnSwap() public {
        PoolId poolId = key.toId();
        assertEq(hook.afterSwapCount(poolId), 0);

        uint256 swapAmount = 0.001 ether;

        /* 
            amountSpecified < 0  →  Exact INPUT  →  "Vou gastar X, me dá o máximo"
            amountSpecified > 0  →  Exact OUTPUT →  "Quero receber X, cobra o necessário"

            zeroForOne = true   →  ETH → TOKEN  →  price limit = MIN_SQRT_PRICE + 1
            zeroForOne = false  →  TOKEN → ETH  →  price limit = MAX_SQRT_PRICE - 1
        */
        swapRouter.swap{value: swapAmount}(
            key,
            SwapParams({
                zeroForOne: true,
                amountSpecified: -int256(swapAmount), // negativo = exact input
                sqrtPriceLimitX96: TickMath.MIN_SQRT_PRICE + 1 // price limit that won't be hit
            }),
            PoolSwapTest.TestSettings({takeClaims: false, settleUsingBurn: false}),
            ZERO_BYTES
        );

        assertEq(hook.afterSwapCount(poolId), 1);
    }

    function test_MultipleSwapsIncrement() public {
        PoolId poolId = key.toId();

        for (uint256 i = 0; i < 3; i++) {
            swapRouter.swap{value: 0.001 ether}(
                key,
                SwapParams({
                    zeroForOne: true,
                    amountSpecified: -int256(0.001 ether), // negativo = exact input
                    sqrtPriceLimitX96: TickMath.MIN_SQRT_PRICE + 1 // price limit that won't be hit
                }),
                PoolSwapTest.TestSettings({takeClaims: false, settleUsingBurn: false}),
                ZERO_BYTES
            );
        }

        assertEq(hook.afterSwapCount(poolId), 3);
    }
}