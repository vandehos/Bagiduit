// BagiDuit web configuration — the ONLY file you need to edit after deploying.
// Values mirror DEPLOY.md.
window.BAGIDUIT_CONFIG = {
  // QDay Aevum Testnet
  chainId: 44005,
  chainName: "QDay Aevum Testnet",
  rpcUrl: "https://rpc-test.qday.info",
  explorerUrl: "https://explorer-test.qday.info",
  nativeSymbol: "tQDAY",

  // Official tUSD8 token on Aevum testnet (6 decimals, EIP-2612 + EIP-3009).
  tusd8Address: "0x456569838f1d43009A91ebA4263147Afd7233483",
  tusd8Decimals: 6,
  // EIP-712 domain of tUSD8 (needed for gasless EIP-3009 signatures).
  tusd8DomainName: "tUSD8",
  tusd8DomainVersion: "2",

  // BagiDuit contract address — [DIISI SETELAH DEPLOY]
  // Deploy is pending testnet gas funding for the deployer wallet
  // (see DEPLOY.md, "Blockers"). Replace this placeholder with the deployed
  // address; the UI shows a warning banner while it is unset.
  bagiDuitAddress: "0x0000000000000000000000000000000000000000",
};
