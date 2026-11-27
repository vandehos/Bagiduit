// BagiDuit web app — talks to the BagiDuit contract on QDay Aevum Testnet.
// Reads work without a wallet (public RPC); writes need a connected wallet.
(function () {
  const cfg = window.BAGIDUIT_CONFIG;
  const ZERO = "0x0000000000000000000000000000000000000000";
  const DEPLOYED = cfg.bagiDuitAddress.toLowerCase() !== ZERO;

  const BAGIDUIT_ABI = [
    "function createSplit(address[] recipients, uint256[] sharesBps, string title) returns (uint256)",
    "function pay(uint256 splitId, uint256 amount)",
    "function payWithAuthorization(uint256 splitId, address from, uint256 amount, uint256 validAfter, uint256 validBefore, bytes32 nonce, uint8 v, bytes32 r, bytes32 s)",
    "function splitCount() view returns (uint256)",
    "function getSplit(uint256 splitId) view returns (address creator, string title, address[] recipients, uint256[] sharesBps, uint256 totalReceived, uint256 paymentCount)",
    "function getRecentPayments(uint256 splitId, uint256 limit) view returns (tuple(address payer, uint256 amount, uint256 timestamp)[])",
    "event SplitCreated(uint256 indexed splitId, address indexed creator, string title, address[] recipients, uint256[] sharesBps)",
  ];
  const TUSD8_ABI = [
    "function approve(address spender, uint256 amount) returns (bool)",
    "function allowance(address owner, address spender) view returns (uint256)",
    "function balanceOf(address account) view returns (uint256)",
  ];

  const $ = (id) => document.getElementById(id);
  const readProvider = new ethers.JsonRpcProvider(cfg.rpcUrl);
  const readContract = DEPLOYED ? new ethers.Contract(cfg.bagiDuitAddress, BAGIDUIT_ABI, readProvider) : null;

  let signer = null;
  let account = null;

  const addrLink = (a) => `<a href="${cfg.explorerUrl}/address/${a}" target="_blank" rel="noopener">${a}</a>`;
  const txLink = (h) => `<a href="${cfg.explorerUrl}/tx/${h}" target="_blank" rel="noopener">${h}</a>`;
  const fmt = (units) => ethers.formatUnits(units, cfg.tusd8Decimals);
  const errText = (e) => (e && (e.shortMessage || e.message)) || String(e);

  // ---------------------------------------------------------------
  // Wallet
  // ---------------------------------------------------------------
  async function ensureChain() {
    const current = await window.ethereum.request({ method: "eth_chainId" });
    if (parseInt(current, 16) === cfg.chainId) return;
    try {
      await window.ethereum.request({
        method: "wallet_switchEthereumChain",
        params: [{ chainId: ethers.toQuantity(cfg.chainId) }],
      });
    } catch (e) {
      if (e.code !== 4902) throw e;
      await window.ethereum.request({
        method: "wallet_addEthereumChain",
        params: [{
          chainId: ethers.toQuantity(cfg.chainId),
          chainName: cfg.chainName,
          rpcUrls: [cfg.rpcUrl],
          blockExplorerUrls: [cfg.explorerUrl],
          nativeCurrency: { name: "tQDAY", symbol: cfg.nativeSymbol, decimals: 18 },
        }],
      });
    }
  }

  async function connect() {
    if (!window.ethereum) throw new Error("Tidak ada wallet EVM di browser ini (pasang MetaMask/Rabby).");
    await ensureChain();
    const provider = new ethers.BrowserProvider(window.ethereum);
    signer = await provider.getSigner();
    account = await signer.getAddress();
    $("accountLabel").textContent = account;
    $("connectBtn").textContent = "Terhubung";
    return account;
  }

  function writeContract() {
    if (!signer) throw new Error("Hubungkan wallet dulu.");
    return new ethers.Contract(cfg.bagiDuitAddress, BAGIDUIT_ABI, signer);
  }

  function tusd8With(signerOrProvider) {
    return new ethers.Contract(cfg.tusd8Address, TUSD8_ABI, signerOrProvider);
  }

  // ---------------------------------------------------------------
  // Create split form
  // ---------------------------------------------------------------
  function addRecipientRow(addressValue, pctValue) {
    const rows = $("recipientRows");
    if (rows.children.length >= 10) return;
    const div = document.createElement("div");
    div.className = "recipient-row";
    div.innerHTML =
      `<input type="text" class="rcpt-addr" placeholder="0x… alamat penerima" value="${addressValue || ""}" />` +
      `<input type="number" class="rcpt-pct" min="0" max="100" step="0.01" placeholder="%" value="${pctValue ?? ""}" />` +
      `<button type="button" class="rcpt-del" title="Hapus">×</button>`;
    div.querySelector(".rcpt-del").onclick = () => { div.remove(); updateShareTotal(); };
    div.querySelector(".rcpt-pct").oninput = updateShareTotal;
    rows.appendChild(div);
    updateShareTotal();
  }

  function readRecipientRows() {
    const rows = [...$("recipientRows").children];
    const recipients = [];
    const sharesBps = [];
    let total = 0;
    for (const row of rows) {
      const addr = row.querySelector(".rcpt-addr").value.trim();
      const pct = parseFloat(row.querySelector(".rcpt-pct").value || "0");
      const bps = Math.round(pct * 100);
      recipients.push(addr);
      sharesBps.push(bps);
      total += bps;
    }
    return { recipients, sharesBps, total };
  }

  function updateShareTotal() {
    const { total } = readRecipientRows();
    $("shareTotal").textContent = `Total: ${(total / 100).toFixed(2)}%` + (total === 10000 ? " ✓" : " (harus 100%)");
  }

  async function createSplit() {
    const out = $("createResult");
    try {
      await connect();
      const title = $("splitTitle").value.trim() || "BagiDuit split";
      const { recipients, sharesBps, total } = readRecipientRows();
      if (recipients.length < 2 || recipients.length > 10) throw new Error("Penerima harus 2–10 alamat.");
      for (const a of recipients) if (!ethers.isAddress(a) || a.toLowerCase() === ZERO) throw new Error(`Alamat tidak valid: ${a}`);
      if (sharesBps.some((s) => s <= 0)) throw new Error("Setiap bagian harus > 0%.");
      if (total !== 10000) throw new Error("Total bagian harus tepat 100%.");

      const nextId = await readContract.splitCount();
      const contract = writeContract();
      const tx = await contract.createSplit(recipients, sharesBps, title);
      out.textContent = `Mengirim transaksi… ${tx.hash}`;
      const receipt = await tx.wait();

      let newId = nextId;
      for (const log of receipt.logs) {
        try {
          const parsed = contract.interface.parseLog(log);
          if (parsed && parsed.name === "SplitCreated") { newId = parsed.args.splitId; break; }
        } catch (_) { /* not our event */ }
      }
      const payUrl = `${location.origin}${location.pathname}?split=${newId}`;
      out.innerHTML =
        `Split #${newId} "${title}" berhasil dibuat.\nTx: ${txLink(receipt.hash)}\n` +
        `Link pembayaran untuk dibagikan: <a href="${payUrl}">${payUrl}</a>`;
      loadSplits();
    } catch (e) {
      out.textContent = "Gagal: " + errText(e);
    }
  }

  // ---------------------------------------------------------------
  // Pay section
  // ---------------------------------------------------------------
  async function renderSplitDetail(id, el) {
    const s = await readContract.getSplit(id);
    const rows = s.recipients.map((a, i) =>
      `<tr><td>${addrLink(a)}</td><td>${(Number(s.sharesBps[i]) / 100).toFixed(2)}%</td></tr>`).join("");
    el.innerHTML =
      `<strong>#${id} — ${s.title}</strong><br/>` +
      `Dibuat oleh ${addrLink(s.creator)} · Total diterima: <strong>${fmt(s.totalReceived)} tUSD8</strong> · ${s.paymentCount} pembayaran` +
      `<table><tr><th>Penerima</th><th>Bagian</th></tr>${rows}</table>`;
    return s;
  }

  async function loadPayDetail() {
    const el = $("paySplitDetail");
    try {
      const id = parseInt($("paySplitId").value || "0", 10);
      await renderSplitDetail(id, el);
    } catch (e) {
      el.textContent = "Gagal memuat: " + errText(e);
    }
  }

  function readPayInputs() {
    const id = parseInt($("paySplitId").value || "0", 10);
    const amountText = $("payAmount").value.trim();
    if (!amountText) throw new Error("Isi jumlah pembayaran.");
    const amount = ethers.parseUnits(amountText, cfg.tusd8Decimals);
    if (amount <= 0n) throw new Error("Jumlah harus > 0.");
    return { id, amount };
  }

  async function payClassic() {
    const out = $("payResult");
    try {
      await connect();
      const { id, amount } = readPayInputs();
      const token = tusd8With(signer);
      const contract = writeContract();
      const allowed = await token.allowance(account, cfg.bagiDuitAddress);
      if (allowed < amount) {
        out.textContent = "Mengirim approve…";
        const atx = await token.approve(cfg.bagiDuitAddress, amount);
        await atx.wait();
        out.innerHTML = `Approve selesai: ${txLink(atx.hash)}\nMengirim pembayaran…`;
      }
      const tx = await contract.pay(id, amount);
      const receipt = await tx.wait();
      out.innerHTML = `Pembayaran ${fmt(amount)} tUSD8 ke split #${id} berhasil dan langsung terbagi ke penerima.\nTx: ${txLink(receipt.hash)}`;
      loadPayDetail();
      loadSplits();
    } catch (e) {
      out.textContent = "Gagal: " + errText(e);
    }
  }

  async function payGasless() {
    const out = $("payResult");
    try {
      await connect();
      const { id, amount } = readPayInputs();
      const validAfter = 0;
      const validBefore = Math.floor(Date.now() / 1000) + 3600;
      const nonce = ethers.hexlify(ethers.randomBytes(32));
      const domain = {
        name: cfg.tusd8DomainName,
        version: cfg.tusd8DomainVersion,
        chainId: cfg.chainId,
        verifyingContract: cfg.tusd8Address,
      };
      const types = {
        TransferWithAuthorization: [
          { name: "from", type: "address" },
          { name: "to", type: "address" },
          { name: "value", type: "uint256" },
          { name: "validAfter", type: "uint256" },
          { name: "validBefore", type: "uint256" },
          { name: "nonce", type: "bytes32" },
        ],
      };
      const value = { from: account, to: cfg.bagiDuitAddress, value: amount, validAfter, validBefore, nonce };
      out.textContent = "Menunggu tanda tangan otorisasi EIP-3009 di wallet…";
      const signature = await signer.signTypedData(domain, types, value);
      const { v, r, s } = ethers.Signature.from(signature);
      const contract = writeContract();
      const tx = await contract.payWithAuthorization(id, account, amount, validAfter, validBefore, nonce, v, r, s);
      const receipt = await tx.wait();
      out.innerHTML =
        `Pembayaran gasless ${fmt(amount)} tUSD8 ke split #${id} berhasil disettle dan terbagi ke penerima.\n` +
        `Tx (relayer): ${txLink(receipt.hash)}`;
      loadPayDetail();
      loadSplits();
    } catch (e) {
      out.textContent = "Gagal: " + errText(e);
    }
  }

  // ---------------------------------------------------------------
  // Split list + settlement history
  // ---------------------------------------------------------------
  async function loadSplits() {
    const el = $("splitList");
    if (!DEPLOYED) {
      el.innerHTML = `<p class="muted">Kontrak belum ter-deploy — daftar split akan muncul setelah alamat di <code>config.js</code> diisi.</p>`;
      return;
    }
    try {
      const count = Number(await readContract.splitCount());
      if (count === 0) { el.innerHTML = `<p class="muted">Belum ada split.</p>`; return; }
      let html = "";
      for (let id = 0; id < count; id++) {
        const s = await readContract.getSplit(id);
        const recent = await readContract.getRecentPayments(id, 5);
        const recips = s.recipients.map((a, i) =>
          `<tr><td>${addrLink(a)}</td><td>${(Number(s.sharesBps[i]) / 100).toFixed(2)}%</td></tr>`).join("");
        const pays = recent.length
          ? recent.map((p) =>
              `<tr><td>${addrLink(p.payer)}</td><td>${fmt(p.amount)} tUSD8</td><td>${new Date(Number(p.timestamp) * 1000).toLocaleString()}</td></tr>`).join("")
          : `<tr><td colspan="3" class="muted">Belum ada pembayaran</td></tr>`;
        html +=
          `<div class="split-card"><h3>#${id} — ${s.title}</h3>` +
          `<div class="small muted">oleh ${addrLink(s.creator)} · total diterima <strong>${fmt(s.totalReceived)} tUSD8</strong> · ${s.paymentCount} pembayaran · ` +
          `<a href="?split=${id}">buka halaman bayar</a></div>` +
          `<table><tr><th>Penerima</th><th>Bagian</th></tr>${recips}</table>` +
          `<table><tr><th>Pembayar</th><th>Jumlah</th><th>Waktu</th></tr>${pays}</table></div>`;
      }
      el.innerHTML = html;
    } catch (e) {
      el.textContent = "Gagal memuat daftar: " + errText(e);
    }
  }

  // ---------------------------------------------------------------
  // Wire up
  // ---------------------------------------------------------------
  function init() {
    if (!DEPLOYED) {
      $("deployWarning").hidden = false;
      for (const id of ["createBtn", "payClassicBtn", "payGaslessBtn"]) $(id).disabled = true;
    }
    addRecipientRow("", 70);
    addRecipientRow("", 30);
    $("addRecipientBtn").onclick = () => addRecipientRow("", "");
    $("connectBtn").onclick = () => connect().catch((e) => { $("accountLabel").textContent = "gagal: " + errText(e); });
    $("createBtn").onclick = createSplit;
    $("loadSplitBtn").onclick = loadPayDetail;
    $("payClassicBtn").onclick = payClassic;
    $("payGaslessBtn").onclick = payGasless;
    $("refreshBtn").onclick = loadSplits;

    const params = new URLSearchParams(location.search);
    if (params.has("split")) {
      $("paySplitId").value = params.get("split");
      if (DEPLOYED) loadPayDetail();
    }
    loadSplits();
  }

  document.addEventListener("DOMContentLoaded", init);
})();
