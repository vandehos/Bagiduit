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

  // BagiDuit contract address — deployed on Aevum testnet 27 Nov 2026
  // (deploy tx 0x080fe938231981ce12f7db4663972d41112ca63f26a9e3c7bfafbfef7adb68c8;
  // see DEPLOY.md for the full deployment + live-test record).
  bagiDuitAddress: "0x05d8F18285503Fc8D522aCC2F52c6c9FFDe35eDF",
};
