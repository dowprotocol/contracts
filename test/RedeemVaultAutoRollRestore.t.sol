// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

// Regression tests for issue #5: a rejected/expired early-withdraw
// request must not permanently disable autoRoll.
//
// Run with Foundry in a harness that resolves forge-std and
// @openzeppelin/contracts (the contracts repo ships sources only):
//   forge test --match-contract RedeemVaultAutoRollRestoreTest

import {Test} from "forge-std/Test.sol";
import {RedeemVault} from "../contracts/RedeemVault.sol";
import {EarlyWithdrawReview} from "../contracts/EarlyWithdrawReview.sol";
import {VaultStore} from "../contracts/VaultStore.sol";

contract MockVaultConfig {
    address public admin;

    constructor(address _admin) {
        admin = _admin;
    }

    function onlyProtocolAndVaultOn() external pure {}

    function onlyVaultOwner(address account) external view {
        require(account == admin, "not admin");
    }

    function earlyExitImmediatePrincipalBpsByStakedDays(
        uint256
    ) external pure returns (uint256) {
        return 5000;
    }

    function earlyExitYieldCoefficientBpsByStakedDays(
        uint256
    ) external pure returns (uint256) {
        return 5000;
    }

    function baseApyBps() external pure returns (uint256) {
        return 1000;
    }
}

contract MockEpochManager {
    uint256 public startAt;
    uint256 public endAt;

    constructor(uint256 _startAt, uint256 _endAt) {
        startAt = _startAt;
        endAt = _endAt;
    }

    function getEpoch(
        uint256
    )
        external
        view
        returns (
            uint256,
            uint256,
            uint256,
            uint256,
            uint256,
            uint256,
            uint256,
            bool
        )
    {
        return (startAt, startAt, endAt, endAt, endAt, 1000, 0, false);
    }

    function isEpochOpen(uint256) external pure returns (bool) {
        return false;
    }
}

contract MockVault {
    function cancelAutoRollDeadlineByEpoch(
        uint256
    ) external pure returns (uint256) {
        return 0; // use the default endAt - 7 days deadline
    }

    function syncRolledPositionDrt(
        address,
        uint256,
        uint256,
        uint256
    ) external pure {}
}

contract RedeemVaultAutoRollRestoreTest is Test {
    uint256 internal constant EPOCH_ID = 1;
    uint256 internal constant POSITION_ID = 1;
    uint256 internal startAt;
    uint256 internal endAt;

    VaultStore internal store;
    RedeemVault internal redeemVault;
    EarlyWithdrawReview internal review;
    MockVault internal vault;
    address internal user = address(0xB0B);
    address internal reviewer = address(0xEEF);
    address internal asset = address(0xA55E7);

    function setUp() public {
        startAt = 1_700_000_000;
        endAt = startAt + 90 days;
        vm.warp(startAt + 1 days);

        store = new VaultStore(address(this));
        MockVaultConfig config = new MockVaultConfig(address(this));
        vault = new MockVault();
        redeemVault = new RedeemVault(
            address(vault),
            address(store),
            address(config)
        );
        review = new EarlyWithdrawReview(
            address(redeemVault),
            address(this),
            address(this)
        );

        store.setLogic(address(redeemVault));
        store.setAuthorizedLogic(address(this), true);
        store.setEpochManager(address(new MockEpochManager(startAt, endAt)));
        store.setCounters(2, 1, 1);
        redeemVault.setEarlyWithdrawReview(address(review));
        review.setReviewer(address(redeemVault), reviewer, true);

        store.upsertPosition(
            POSITION_ID,
            user,
            asset,
            100 ether,
            100 ether,
            0,
            startAt,
            endAt,
            endAt - startAt,
            EPOCH_ID,
            true, // autoRoll on
            uint8(VaultStore.PositionStatus.Active)
        );
        store.setPositionInterestEndAtSnapshot(POSITION_ID, endAt);
    }

    function _autoRoll() internal view returns (bool autoRoll) {
        (, , , , , , , , , , autoRoll, ) = store.positions(POSITION_ID);
    }

    function _request() internal returns (uint256 requestId) {
        vm.prank(user);
        requestId = redeemVault.earlyWithdraw(POSITION_ID);
        assertFalse(_autoRoll(), "request disables autoRoll while pending");
    }

    function testRejectedRequestRestoresAutoRoll() public {
        uint256 requestId = _request();
        vm.prank(reviewer);
        review.reviewEarlyWithdrawRequest(
            address(redeemVault),
            requestId,
            false
        );
        assertTrue(_autoRoll(), "rejection restores autoRoll");
    }

    function testExpiredRequestRestoresAutoRoll() public {
        _request();
        // Past the 14-day review deadline, before cancel deadline.
        vm.warp(startAt + 16 days);
        vm.prank(address(vault));
        redeemVault.ensureNoPendingEarlyWithdraw(POSITION_ID);
        assertTrue(_autoRoll(), "expiry restores autoRoll");
    }

    function testNoRestoreAfterCancelDeadline() public {
        vm.warp(startAt + 80 days);
        uint256 requestId = _request();
        // Cancel deadline is endAt - 7 days = startAt + 83 days.
        vm.warp(startAt + 84 days);
        vm.prank(reviewer);
        review.reviewEarlyWithdrawRequest(
            address(redeemVault),
            requestId,
            false
        );
        assertFalse(_autoRoll(), "no restore after cancel deadline");
    }
}
