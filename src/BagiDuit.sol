// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @notice Minimal ERC-20 surface BagiDuit relies on.
interface IERC20Like {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
}

/// @notice tUSD8 on the Aevum testnet additionally speaks EIP-3009
///         (transfer with authorization), which enables gasless payments:
///         the payer signs an authorization off-chain and anyone may relay it.
interface ITUSD8 is IERC20Like {
    function transferWithAuthorization(
        address from,
        address to,
        uint256 value,
        uint256 validAfter,
        uint256 validBefore,
        bytes32 nonce,
        uint8 v,
        bytes32 r,
        bytes32 s
    ) external;
}

/// @title BagiDuit — split-payment links for tUSD8 on Aevum testnet (44005)
/// @notice A split defines 2–10 recipients and their shares in basis points.
///         Anyone can pay a split; the full amount is pulled in tUSD8 and
///         distributed pro-rata to the recipients in the same transaction.
///         Rounding dust always lands with the first recipient, so the
///         distributed total equals the paid amount exactly.
/// @dev Written from scratch for the Aevum Builder Challenge #1. The
///      reentrancy guard and safe-transfer helpers are self-contained
///      (semantics modeled on the well-known OpenZeppelin patterns, which
///      are credited in the README); no external library code is imported.
contract BagiDuit {
    // ------------------------------------------------------------------
    // Constants
    // ------------------------------------------------------------------
    uint256 public constant MIN_RECIPIENTS = 2;
    uint256 public constant MAX_RECIPIENTS = 10;
    uint256 public constant BPS_TOTAL = 10_000;

    // ------------------------------------------------------------------
    // Errors
    // ------------------------------------------------------------------
    error ZeroToken();
    error SplitNotFound(uint256 splitId);
    error InvalidRecipientCount(uint256 count);
    error LengthMismatch();
    error ZeroRecipient(uint256 index);
    error ZeroShare(uint256 index);
    error SharesMustTotal10000(uint256 total);
    error ZeroAmount();
    error TransferFailed();
    error ReentrantCall();

    // ------------------------------------------------------------------
    // Events
    // ------------------------------------------------------------------
    event SplitCreated(
        uint256 indexed splitId, address indexed creator, string title, address[] recipients, uint256[] sharesBps
    );
    event PaymentSettled(uint256 indexed splitId, address indexed payer, uint256 amount);
    event SharePaid(uint256 indexed splitId, address indexed recipient, uint256 amount);

    // ------------------------------------------------------------------
    // Storage
    // ------------------------------------------------------------------
    struct Split {
        address creator;
        string title;
        address[] recipients;
        uint256[] sharesBps;
        uint256 totalReceived;
        uint256 paymentCount;
    }

    struct Payment {
        address payer;
        uint256 amount;
        uint256 timestamp;
    }

    /// @notice The tUSD8 token this contract settles in (immutable).
    ITUSD8 public immutable token;

    /// @notice Total number of splits ever created; also the next split id.
    uint256 public splitCount;

    mapping(uint256 => Split) private _splits;
    mapping(uint256 => Payment[]) private _payments;

    // Reentrancy guard state (1 = idle, 2 = entered).
    uint256 private _guardStatus = 1;

    modifier nonReentrant() {
        if (_guardStatus != 1) revert ReentrantCall();
        _guardStatus = 2;
        _;
        _guardStatus = 1;
    }

    constructor(address token_) {
        if (token_ == address(0)) revert ZeroToken();
        token = ITUSD8(token_);
    }

    // ------------------------------------------------------------------
    // Core: create
    // ------------------------------------------------------------------
    /// @notice Create a new split. Shares are basis points and must total
    ///         exactly 10_000 (100%).
    /// @param recipients 2–10 non-zero addresses.
    /// @param sharesBps One share per recipient, each > 0, summing to 10_000.
    /// @param title Human-readable label shown in the payment link / dashboard.
    /// @return splitId The id of the newly created split.
    function createSplit(address[] calldata recipients, uint256[] calldata sharesBps, string calldata title)
        external
        returns (uint256 splitId)
    {
        uint256 count = recipients.length;
        if (count < MIN_RECIPIENTS || count > MAX_RECIPIENTS) revert InvalidRecipientCount(count);
        if (sharesBps.length != count) revert LengthMismatch();

        uint256 total;
        for (uint256 i = 0; i < count; ++i) {
            if (recipients[i] == address(0)) revert ZeroRecipient(i);
            if (sharesBps[i] == 0) revert ZeroShare(i);
            total += sharesBps[i];
        }
        if (total != BPS_TOTAL) revert SharesMustTotal10000(total);

        splitId = splitCount++;
        Split storage s = _splits[splitId];
        s.creator = msg.sender;
        s.title = title;
        s.recipients = recipients;
        s.sharesBps = sharesBps;

        emit SplitCreated(splitId, msg.sender, title, recipients, sharesBps);
    }

    // ------------------------------------------------------------------
    // Core: pay (classic approve + transferFrom)
    // ------------------------------------------------------------------
    /// @notice Pay `amount` of tUSD8 into split `splitId`. The caller must
    ///         have approved this contract for at least `amount` beforehand.
    ///         The amount is distributed to the recipients immediately.
    function pay(uint256 splitId, uint256 amount) external nonReentrant {
        Split storage s = _splitOrRevert(splitId);
        if (amount == 0) revert ZeroAmount();
        _safeTransferFrom(address(token), msg.sender, address(this), amount);
        _settle(splitId, s, msg.sender, amount);
    }

    // ------------------------------------------------------------------
    // Core: pay (gasless, EIP-3009 signed authorization)
    // ------------------------------------------------------------------
    /// @notice Settle a payment using the payer's off-chain EIP-3009
    ///         authorization. The payer never sends a transaction and needs
    ///         no gas token and no prior approval; any relayer may submit.
    ///         The authorization must name this contract as recipient (`to`)
    ///         and is consumed exactly once by the token contract.
    function payWithAuthorization(
        uint256 splitId,
        address from,
        uint256 amount,
        uint256 validAfter,
        uint256 validBefore,
        bytes32 nonce,
        uint8 v,
        bytes32 r,
        bytes32 s
    ) external nonReentrant {
        Split storage sp = _splitOrRevert(splitId);
        if (amount == 0) revert ZeroAmount();
        token.transferWithAuthorization(from, address(this), amount, validAfter, validBefore, nonce, v, r, s);
        _settle(splitId, sp, from, amount);
    }

    // ------------------------------------------------------------------
    // Views
    // ------------------------------------------------------------------
    /// @notice Full split record.
    function getSplit(uint256 splitId)
        external
        view
        returns (
            address creator,
            string memory title,
            address[] memory recipients,
            uint256[] memory sharesBps,
            uint256 totalReceived,
            uint256 paymentCount
        )
    {
        Split storage s = _splitOrRevert(splitId);
        return (s.creator, s.title, s.recipients, s.sharesBps, s.totalReceived, s.paymentCount);
    }

    /// @notice Number of settled payments recorded for a split.
    function getPaymentCount(uint256 splitId) external view returns (uint256) {
        _splitOrRevert(splitId);
        return _payments[splitId].length;
    }

    /// @notice One recorded payment (chronological index).
    function getPayment(uint256 splitId, uint256 index)
        external
        view
        returns (address payer, uint256 amount, uint256 timestamp)
    {
        _splitOrRevert(splitId);
        Payment storage p = _payments[splitId][index];
        return (p.payer, p.amount, p.timestamp);
    }

    /// @notice The most recent `limit` payments of a split, oldest first.
    function getRecentPayments(uint256 splitId, uint256 limit) external view returns (Payment[] memory) {
        _splitOrRevert(splitId);
        Payment[] storage all = _payments[splitId];
        uint256 n = all.length;
        uint256 take = limit < n ? limit : n;
        Payment[] memory out = new Payment[](take);
        for (uint256 i = 0; i < take; ++i) {
            out[i] = all[n - take + i];
        }
        return out;
    }

    // ------------------------------------------------------------------
    // Internals
    // ------------------------------------------------------------------
    function _splitOrRevert(uint256 splitId) internal view returns (Split storage s) {
        if (splitId >= splitCount) revert SplitNotFound(splitId);
        s = _splits[splitId];
    }

    /// @dev Distributes `amount` (already held by this contract) pro-rata.
    ///      Recipients 1..n-1 receive floor(amount * bps / 10_000); the first
    ///      recipient receives the remainder, which concentrates all rounding
    ///      dust there and makes the distributed sum exactly `amount`.
    function _settle(uint256 splitId, Split storage s, address payer, uint256 amount) internal {
        uint256 count = s.recipients.length;
        uint256 paidToOthers;
        for (uint256 i = 1; i < count; ++i) {
            uint256 share = (amount * s.sharesBps[i]) / BPS_TOTAL;
            paidToOthers += share;
            _safeTransfer(address(token), s.recipients[i], share);
            emit SharePaid(splitId, s.recipients[i], share);
        }
        uint256 firstShare = amount - paidToOthers;
        _safeTransfer(address(token), s.recipients[0], firstShare);
        emit SharePaid(splitId, s.recipients[0], firstShare);

        s.totalReceived += amount;
        s.paymentCount += 1;
        _payments[splitId].push(Payment({payer: payer, amount: amount, timestamp: block.timestamp}));

        emit PaymentSettled(splitId, payer, amount);
    }

    /// @dev SafeERC20-style transfer: succeeds for tokens returning true,
    ///      returning nothing, and reverts for anything else.
    function _safeTransfer(address token_, address to, uint256 amount) internal {
        (bool ok, bytes memory data) = token_.call(abi.encodeWithSelector(IERC20Like.transfer.selector, to, amount));
        if (!ok || (data.length != 0 && !abi.decode(data, (bool)))) revert TransferFailed();
    }

    function _safeTransferFrom(address token_, address from, address to, uint256 amount) internal {
        (bool ok, bytes memory data) =
            token_.call(abi.encodeWithSelector(IERC20Like.transferFrom.selector, from, to, amount));
        if (!ok || (data.length != 0 && !abi.decode(data, (bool)))) revert TransferFailed();
    }
}
