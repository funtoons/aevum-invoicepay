# Aevum InvoicePay

Escrowed invoice payments in tUSD8 on QDay Aevum Testnet — built for
**Aevum Builder Challenge #1** (Invoice Payments track), 16 Nov – 11 Dec 2026.

## Problem

Freelancers and small businesses that invoice in stablecoins have no simple,
trust-minimized way to get paid: either the payer sends first and trusts the
seller to deliver, or the seller delivers first and trusts the payer to pay.
InvoicePay puts the payment in escrow on-chain, so neither side has to trust
the other with the full amount.

## How it works

1. **Seller creates an invoice** — `createInvoice(payer, amount, dueAt, memo)`.
   The invoice names the exact payer address (confirmation of payee).
2. **Payer pays into escrow** — `payInvoice(id)` pulls tUSD8 into the contract.
3. **Seller releases** — `release(id)` sends the escrowed tUSD8 to the seller.
4. **Safety valves** — the seller can `refund(id)` any time before release;
   if the seller never releases, the payer can `timeoutRefund(id)` after the
   due date + 7 days. Unpaid invoices can be cancelled with `cancelInvoice(id)`.

No fees, no owner, no upgradeability. One contract, one token (tUSD8).

## Contracts

| Item | Value |
| --- | --- |
| Network | QDay Aevum Testnet (chain 44005) |
| RPC | https://rpc-test.qday.info |
| Token | tUSD8 `0x456569838f1d43009A91ebA4263147Afd7233483` (6 decimals) |
| InvoicePay | `0x1224A36812b727718B6C0B8703f8C947a9616A49` |
| Explorer | https://explorer-test.qday.info |

## Live deployment proof (11 Dec 2026)

- Deploy tx: https://explorer-test.qday.info/tx/0x3b2006897a93d35d143566c13c0e7bcb93a882d91e48499fe6f6534571d260b7
- Contract: https://explorer-test.qday.info/address/0x1224A36812b727718B6C0B8703f8C947a9616A49
- Demo invoice #0 (1 tUSD8, create → approve → pay into escrow → release):
  - create: https://explorer-test.qday.info/tx/0xa7a00ae8e91314763ba290b4b1e2ffbb218c53e772540d1ac1cbdfa73ee9a353
  - approve: https://explorer-test.qday.info/tx/0x33119c8c0a4ce0bb4cab2ccc8be826f3a4e9839a7b4c1e83e477288db4591380
  - pay: https://explorer-test.qday.info/tx/0x0498ca0d181b0a222e1064b9b4a866b59edffbc0a9864e26b00f189bd998d9c2
  - release: https://explorer-test.qday.info/tx/0x8c40f1eab863d1b19c6dd4bc433ae1b46acdb2f5d2f1fa7007e215744ee2ff84

## Run the tests

```sh
forge test
```

9 tests cover the full lifecycle: create → pay → release, designated-payer
only, double-pay revert, seller-only release, seller refund, cancel-unpaid,
timeout refund after grace, and zero-amount / past-due reverts.

## Deploy

```sh
forge script script/Deploy.s.sol:Deploy \
  --rpc-url https://rpc-test.qday.info --broadcast \
  --private-key $PRIVATE_KEY
```

The deployer needs testnet tQDAY for gas (faucet: https://faucet.qday.info
or `/faucet` in the QDay Discord #faucet channel).

## Demo

`demo/index.html` is a static page: connect a wallet on Aevum Testnet,
create an invoice, pay it, and release/refund — no build step, no backend.

## License

MIT. See `LICENSE`.
