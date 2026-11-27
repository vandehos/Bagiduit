// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {MockTUSD8} from "./MockTUSD8.sol";
import {BagiDuit} from "../../src/BagiDuit.sol";

/// @notice Malicious token used by the test suite: while BagiDuit is pulling
///         funds via `transferFrom`, this token tries to re-enter
///         `BagiDuit.pay`. The reentrant call must hit the reentrancy guard
///         and take the whole payment down with it.
contract EvilToken is MockTUSD8 {
    BagiDuit public target;
    uint256 public targetSplitId;
    bool public armed;

    function arm(address target_, uint256 splitId_) external {
        target = BagiDuit(target_);
        targetSplitId = splitId_;
        armed = true;
    }

    function transferFrom(address from, address to, uint256 amount) public override returns (bool) {
        bool ok = super.transferFrom(from, to, amount);
        if (armed && address(target) != address(0)) {
            armed = false;
            // Re-enter while the outer pay() is still in flight.
            target.pay(targetSplitId, 1);
        }
        return ok;
    }
}
