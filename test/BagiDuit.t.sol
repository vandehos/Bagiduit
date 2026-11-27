// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BagiDuit} from "../src/BagiDuit.sol";
import {MockTUSD8} from "./mocks/MockTUSD8.sol";
import {EvilToken} from "./mocks/EvilToken.sol";

/// @dev Minimal cheatcode interface (the standard hevm address), declared
///      locally so the suite needs no external test library.
interface CheatCodes {
    function prank(address msgSender) external;
    function addr(uint256 privateKey) external returns (address);
    function sign(uint256 privateKey, bytes32 digest) external returns (uint8 v, bytes32 r, bytes32 s);
    function expectRevert() external;
    function expectEmit(bool checkTopic1, bool checkTopic2, bool checkTopic3, bool checkData, address emitter)
        external;
}

/// @dev Tiny assertion helpers: a failed assertion reverts, failing the test.
abstract contract MiniTest {
    CheatCodes internal constant vm = CheatCodes(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);

    function assertTrue(bool cond, string memory why) internal pure {
        if (!cond) revert(why);
    }

    function assertEq(uint256 a, uint256 b, string memory why) internal pure {
        if (a != b) revert(why);
    }

    function assertEq(address a, address b, string memory why) internal pure {
        if (a != b) revert(why);
    }
}

contract BagiDuitTest is MiniTest {
    // Re-declared for expectEmit matching.
    event SharePaid(uint256 indexed splitId, address indexed recipient, uint256 amount);

    MockTUSD8 internal token;
    BagiDuit internal bagiduit;

    uint256 internal constant PAYER_KEY = 0xA11CE;
    uint256 internal constant OTHER_KEY = 0xBAD5EED;
    address internal payer;
    address internal relayer = address(0xBE1A);
    address internal creator = address(0xC0FFEE);
    address internal r1 = address(0xB1);
    address internal r2 = address(0xB2);
    address internal r3 = address(0xB3);

    uint256 internal constant ONE = 1_000_000; // 1 tUSD8 (6 decimals)

    function setUp() public {
        token = new MockTUSD8();
        bagiduit = new BagiDuit(address(token));
        payer = vm.addr(PAYER_KEY);
        token.mint(payer, 1_000 * ONE);
    }

    // ---------------------------------------------------------------
    // Helpers
    // ---------------------------------------------------------------
    function _recipients3() internal view returns (address[] memory recips) {
        recips = new address[](3);
        recips[0] = r1;
        recips[1] = r2;
        recips[2] = r3;
    }

    function _shares(uint256 a, uint256 b, uint256 c) internal pure returns (uint256[] memory sh) {
        sh = new uint256[](3);
        sh[0] = a;
        sh[1] = b;
        sh[2] = c;
    }

    function _createDefault() internal returns (uint256 splitId) {
        vm.prank(creator);
        splitId = bagiduit.createSplit(_recipients3(), _shares(7000, 2000, 1000), "Warung Kopi Senja");
    }

    function _authDigest(address from, uint256 value, uint256 validAfter, uint256 validBefore, bytes32 nonce)
        internal
        view
        returns (bytes32)
    {
        bytes32 structHash = keccak256(
            abi.encode(
                token.TRANSFER_WITH_AUTHORIZATION_TYPEHASH(),
                from,
                address(bagiduit),
                value,
                validAfter,
                validBefore,
                nonce
            )
        );
        return keccak256(abi.encodePacked("\x19\x01", token.DOMAIN_SEPARATOR(), structHash));
    }

    // ---------------------------------------------------------------
    // createSplit: happy path
    // ---------------------------------------------------------------
    function test_CreateSplit_StoresData() public {
        uint256 splitId = _createDefault();
        assertEq(splitId, 0, "first split id must be 0");
        assertEq(bagiduit.splitCount(), 1, "splitCount must be 1");

        (address c, string memory title, address[] memory recips, uint256[] memory sh, uint256 total, uint256 count) =
            bagiduit.getSplit(splitId);
        assertEq(c, creator, "creator mismatch");
        assertTrue(keccak256(bytes(title)) == keccak256(bytes("Warung Kopi Senja")), "title mismatch");
        assertEq(recips.length, 3, "recipients length");
        assertEq(recips[0], r1, "recipient 0");
        assertEq(recips[1], r2, "recipient 1");
        assertEq(recips[2], r3, "recipient 2");
        assertEq(sh[0], 7000, "share 0");
        assertEq(sh[1], 2000, "share 1");
        assertEq(sh[2], 1000, "share 2");
        assertEq(total, 0, "totalReceived starts at 0");
        assertEq(count, 0, "paymentCount starts at 0");
    }

    function test_CreateSplit_TenRecipientsOk() public {
        address[] memory recips = new address[](10);
        uint256[] memory sh = new uint256[](10);
        for (uint256 i = 0; i < 10; ++i) {
            recips[i] = address(uint160(0x1000 + i));
            sh[i] = 1000;
        }
        uint256 splitId = bagiduit.createSplit(recips, sh, "Sepuluh");
        assertEq(splitId, 0, "split id");
    }

    // ---------------------------------------------------------------
    // createSplit: validation failures
    // ---------------------------------------------------------------
    function test_CreateSplit_RevertsSingleRecipient() public {
        address[] memory recips = new address[](1);
        recips[0] = r1;
        uint256[] memory sh = new uint256[](1);
        sh[0] = 10_000;
        vm.expectRevert();
        bagiduit.createSplit(recips, sh, "Solo");
    }

    function test_CreateSplit_RevertsElevenRecipients() public {
        address[] memory recips = new address[](11);
        uint256[] memory sh = new uint256[](11);
        for (uint256 i = 0; i < 11; ++i) {
            recips[i] = address(uint160(0x2000 + i));
            sh[i] = i == 0 ? 1000 : 900;
        }
        vm.expectRevert();
        bagiduit.createSplit(recips, sh, "Sebelas");
    }

    function test_CreateSplit_RevertsZeroAddress() public {
        address[] memory recips = _recipients3();
        recips[1] = address(0);
        vm.expectRevert();
        bagiduit.createSplit(recips, _shares(7000, 2000, 1000), "Nol");
    }

    function test_CreateSplit_RevertsLengthMismatch() public {
        uint256[] memory sh = new uint256[](2);
        sh[0] = 5000;
        sh[1] = 5000;
        vm.expectRevert();
        bagiduit.createSplit(_recipients3(), sh, "Mismatch");
    }

    function test_CreateSplit_RevertsZeroShare() public {
        vm.expectRevert();
        bagiduit.createSplit(_recipients3(), _shares(8000, 2000, 0), "ZeroShare");
    }

    function test_CreateSplit_RevertsBadTotal() public {
        vm.expectRevert();
        bagiduit.createSplit(_recipients3(), _shares(7000, 2000, 999), "Kurang");
    }

    // ---------------------------------------------------------------
    // pay: distribution math incl. dust
    // ---------------------------------------------------------------
    function test_Pay_ProRataWithDustToFirst() public {
        uint256 splitId = _createDefault();
        uint256 amount = 1_000_003; // 1.000003 tUSD8 — engineered for dust

        vm.prank(payer);
        token.approve(address(bagiduit), amount);

        // First log of the settlement is SharePaid for recipients[1]:
        // floor(1_000_003 * 2000 / 10_000) = 200_000.
        vm.expectEmit(true, true, false, true, address(bagiduit));
        emit SharePaid(splitId, r2, 200_000);

        vm.prank(payer);
        bagiduit.pay(splitId, amount);

        // floor shares: r2 = 200_000, r3 = 100_000; r1 gets the remainder
        // 1_000_003 - 300_000 = 700_003 (includes the 3 units of dust).
        assertEq(token.balanceOf(r1), 700_003, "r1 must receive remainder incl. dust");
        assertEq(token.balanceOf(r2), 200_000, "r2 share");
        assertEq(token.balanceOf(r3), 100_000, "r3 share");
        assertEq(token.balanceOf(address(bagiduit)), 0, "contract must not keep funds");
        assertEq(token.balanceOf(payer), 1_000 * ONE - amount, "payer debited exactly");

        (,,,, uint256 total, uint256 count) = bagiduit.getSplit(splitId);
        assertEq(total, amount, "totalReceived");
        assertEq(count, 1, "paymentCount");

        (address p, uint256 amt, uint256 ts) = bagiduit.getPayment(splitId, 0);
        assertEq(p, payer, "payment payer");
        assertEq(amt, amount, "payment amount");
        assertTrue(ts > 0, "payment timestamp recorded");
    }

    function test_Pay_ExactDivision() public {
        uint256 splitId = _createDefault();
        uint256 amount = 10 * ONE;
        vm.prank(payer);
        token.approve(address(bagiduit), amount);
        vm.prank(payer);
        bagiduit.pay(splitId, amount);
        assertEq(token.balanceOf(r1), 7 * ONE, "r1 70%");
        assertEq(token.balanceOf(r2), 2 * ONE, "r2 20%");
        assertEq(token.balanceOf(r3), 1 * ONE, "r3 10%");
    }

    function test_Pay_RevertsWithoutApproval() public {
        uint256 splitId = _createDefault();
        vm.prank(payer);
        vm.expectRevert();
        bagiduit.pay(splitId, ONE);
    }

    function test_Pay_RevertsZeroAmount() public {
        uint256 splitId = _createDefault();
        vm.prank(payer);
        vm.expectRevert();
        bagiduit.pay(splitId, 0);
    }

    function test_Pay_RevertsUnknownSplit() public {
        vm.prank(payer);
        vm.expectRevert();
        bagiduit.pay(42, ONE);
    }

    function test_MultiplePayments_AccumulateHistory() public {
        uint256 splitId = _createDefault();
        vm.prank(payer);
        token.approve(address(bagiduit), 3 * ONE);
        vm.prank(payer);
        bagiduit.pay(splitId, ONE);
        vm.prank(payer);
        bagiduit.pay(splitId, 2 * ONE);

        (,,,, uint256 total, uint256 count) = bagiduit.getSplit(splitId);
        assertEq(total, 3 * ONE, "total accumulates");
        assertEq(count, 2, "two payments");
        assertEq(bagiduit.getPaymentCount(splitId), 2, "history length");

        BagiDuit.Payment[] memory recent = bagiduit.getRecentPayments(splitId, 10);
        assertEq(recent.length, 2, "recent length");
        assertEq(recent[0].amount, ONE, "first payment first");
        assertEq(recent[1].amount, 2 * ONE, "second payment second");
    }

    // ---------------------------------------------------------------
    // payWithAuthorization: EIP-3009 gasless path
    // ---------------------------------------------------------------
    function test_PayWithAuthorization_RelayerSubmits() public {
        uint256 splitId = _createDefault();
        uint256 amount = 5 * ONE;
        bytes32 nonce = keccak256("nonce-1");
        uint256 validAfter = 0;
        uint256 validBefore = 1_000_000; // test clock starts at 1

        bytes32 digest = _authDigest(payer, amount, validAfter, validBefore, nonce);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(PAYER_KEY, digest);

        // No approval was ever given — the signature alone must suffice.
        assertEq(token.allowance(payer, address(bagiduit)), 0, "no allowance expected");

        vm.prank(relayer);
        bagiduit.payWithAuthorization(splitId, payer, amount, validAfter, validBefore, nonce, v, r, s);

        assertEq(token.balanceOf(r1), 3_500_000, "r1 70% of 5");
        assertEq(token.balanceOf(r2), 1_000_000, "r2 20% of 5");
        assertEq(token.balanceOf(r3), 500_000, "r3 10% of 5");
        assertEq(token.balanceOf(payer), 1_000 * ONE - amount, "payer debited");
        assertTrue(token.authorizationState(payer, nonce), "authorization consumed");

        (address p, uint256 amt,) = bagiduit.getPayment(splitId, 0);
        assertEq(p, payer, "payment recorded under payer, not relayer");
        assertEq(amt, amount, "payment amount");
    }

    function test_PayWithAuthorization_ReplayReverts() public {
        uint256 splitId = _createDefault();
        uint256 amount = ONE;
        bytes32 nonce = keccak256("nonce-replay");
        bytes32 digest = _authDigest(payer, amount, 0, 1_000_000, nonce);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(PAYER_KEY, digest);

        vm.prank(relayer);
        bagiduit.payWithAuthorization(splitId, payer, amount, 0, 1_000_000, nonce, v, r, s);

        vm.prank(relayer);
        vm.expectRevert();
        bagiduit.payWithAuthorization(splitId, payer, amount, 0, 1_000_000, nonce, v, r, s);
    }

    function test_PayWithAuthorization_ExpiredReverts() public {
        uint256 splitId = _createDefault();
        uint256 amount = ONE;
        bytes32 nonce = keccak256("nonce-expired");
        // validBefore = 0 is already in the past (test clock starts at 1).
        bytes32 digest = _authDigest(payer, amount, 0, 0, nonce);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(PAYER_KEY, digest);

        vm.prank(relayer);
        vm.expectRevert();
        bagiduit.payWithAuthorization(splitId, payer, amount, 0, 0, nonce, v, r, s);
    }

    function test_PayWithAuthorization_WrongSignerReverts() public {
        uint256 splitId = _createDefault();
        uint256 amount = ONE;
        bytes32 nonce = keccak256("nonce-wrong");
        bytes32 digest = _authDigest(payer, amount, 0, 1_000_000, nonce);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(OTHER_KEY, digest);

        vm.prank(relayer);
        vm.expectRevert();
        bagiduit.payWithAuthorization(splitId, payer, amount, 0, 1_000_000, nonce, v, r, s);
    }

    // ---------------------------------------------------------------
    // Reentrancy
    // ---------------------------------------------------------------
    function test_Reentrancy_Blocked() public {
        EvilToken evil = new EvilToken();
        BagiDuit guarded = new BagiDuit(address(evil));

        address[] memory recips = new address[](2);
        recips[0] = r1;
        recips[1] = r2;
        uint256[] memory sh = new uint256[](2);
        sh[0] = 6000;
        sh[1] = 4000;
        uint256 splitId = guarded.createSplit(recips, sh, "Guarded");

        evil.mint(payer, 10 * ONE);
        vm.prank(payer);
        evil.approve(address(guarded), 10 * ONE);
        evil.arm(address(guarded), splitId);

        vm.prank(payer);
        vm.expectRevert();
        guarded.pay(splitId, ONE);

        // The whole payment rolled back: nobody got anything.
        assertEq(evil.balanceOf(payer), 10 * ONE, "payer funds restored after blocked reentry");
        assertEq(evil.balanceOf(r1), 0, "r1 got nothing");
        assertEq(evil.balanceOf(r2), 0, "r2 got nothing");
    }
}
