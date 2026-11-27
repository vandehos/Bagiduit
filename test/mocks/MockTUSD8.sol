// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @notice Test double for tUSD8 (Aevum testnet, 0x456569838f1d43009A91ebA4263147Afd7233483).
/// @dev Mirrors the real token where it matters for BagiDuit: 6 decimals,
///      EIP-712 domain name "tUSD8" / version "2", EIP-2612 `permit`, and
///      EIP-3009 `transferWithAuthorization` / `authorizationState`, following
///      the same semantics as fiat-backed tokens of the USDC family.
///      `mint` is permissionless here — this contract is a test mock only.
contract MockTUSD8 {
    string public constant name = "tUSD8";
    string public constant symbol = "tUSD8";
    uint8 public constant decimals = 6;

    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    /// @notice EIP-2612 permit nonces, per owner.
    mapping(address => uint256) public nonces;

    /// @notice EIP-3009 consumed authorizations: authorizer => nonce => used.
    mapping(address => mapping(bytes32 => bool)) public authorizationState;

    bytes32 public immutable DOMAIN_SEPARATOR;

    bytes32 public constant EIP712_DOMAIN_TYPEHASH =
        keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)");
    bytes32 public constant PERMIT_TYPEHASH =
        keccak256("Permit(address owner,address spender,uint256 value,uint256 nonce,uint256 deadline)");
    bytes32 public constant TRANSFER_WITH_AUTHORIZATION_TYPEHASH =
        keccak256("TransferWithAuthorization(address from,address to,uint256 value,uint256 validAfter,uint256 validBefore,bytes32 nonce)");

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event AuthorizationUsed(address indexed authorizer, bytes32 indexed nonce);

    constructor() {
        DOMAIN_SEPARATOR = keccak256(
            abi.encode(
                EIP712_DOMAIN_TYPEHASH,
                keccak256(bytes("tUSD8")),
                keccak256(bytes("2")),
                block.chainid,
                address(this)
            )
        );
    }

    // ------------------------------------------------------------------
    // ERC-20
    // ------------------------------------------------------------------
    function mint(address to, uint256 amount) external {
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external virtual returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) public virtual returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        require(allowed >= amount, "MockTUSD8: insufficient allowance");
        if (allowed != type(uint256).max) {
            allowance[from][msg.sender] = allowed - amount;
        }
        _transfer(from, to, amount);
        return true;
    }

    // ------------------------------------------------------------------
    // EIP-2612 permit
    // ------------------------------------------------------------------
    function permit(address owner, address spender, uint256 value, uint256 deadline, uint8 v, bytes32 r, bytes32 s)
        external
    {
        require(block.timestamp <= deadline, "MockTUSD8: permit expired");
        bytes32 structHash = keccak256(abi.encode(PERMIT_TYPEHASH, owner, spender, value, nonces[owner]++, deadline));
        address signer = _recover(structHash, v, r, s);
        require(signer != address(0) && signer == owner, "MockTUSD8: invalid permit signature");
        allowance[owner][spender] = value;
        emit Approval(owner, spender, value);
    }

    // ------------------------------------------------------------------
    // EIP-3009 transfer with authorization
    // ------------------------------------------------------------------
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
    ) external {
        require(block.timestamp > validAfter, "MockTUSD8: authorization not yet valid");
        require(block.timestamp < validBefore, "MockTUSD8: authorization expired");
        require(!authorizationState[from][nonce], "MockTUSD8: authorization already used");

        bytes32 structHash =
            keccak256(abi.encode(TRANSFER_WITH_AUTHORIZATION_TYPEHASH, from, to, value, validAfter, validBefore, nonce));
        address signer = _recover(structHash, v, r, s);
        require(signer != address(0) && signer == from, "MockTUSD8: invalid authorization signature");

        authorizationState[from][nonce] = true;
        emit AuthorizationUsed(from, nonce);
        _transfer(from, to, value);
    }

    // ------------------------------------------------------------------
    // Internals
    // ------------------------------------------------------------------
    function _transfer(address from, address to, uint256 amount) internal {
        require(balanceOf[from] >= amount, "MockTUSD8: insufficient balance");
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
    }

    function _recover(bytes32 structHash, uint8 v, bytes32 r, bytes32 s) internal view returns (address) {
        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
        return ecrecover(digest, v, r, s);
    }
}
