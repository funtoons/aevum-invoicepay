// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title Aevum InvoicePay
/// @notice Escrowed invoice payments in tUSD8 on QDay Aevum Testnet.
/// @dev Flow: seller creates an invoice -> payer pays into escrow ->
///      seller releases to themselves, or refunds the payer.
///      If a paid invoice is never released, the payer can reclaim the
///      escrow after due date + GRACE. No fees, no owner, no upgrade.
///      Built for Aevum Builder Challenge #1 (Invoice Payments track).
interface IERC20 {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
    function allowance(address owner, address spender) external view returns (uint256);
}

contract InvoicePay {
    enum Status {
        Open, // created, unpaid
        Paid, // funds in escrow
        Released, // funds sent to seller
        Refunded, // funds returned to payer
        Cancelled // cancelled before payment
    }

    struct Invoice {
        address seller;
        address payer;
        uint256 amount;
        uint256 dueAt;
        Status status;
        string memo;
    }

    IERC20 public immutable token;
    uint256 public constant GRACE = 7 days;
    uint256 public nextInvoiceId;

    mapping(uint256 => Invoice) public invoices;

    event InvoiceCreated(
        uint256 indexed id, address indexed seller, address indexed payer, uint256 amount, uint256 dueAt
    );
    event InvoicePaid(uint256 indexed id, address indexed payer, uint256 amount);
    event InvoiceReleased(uint256 indexed id, address indexed seller, uint256 amount);
    event InvoiceRefunded(uint256 indexed id, address indexed payer, uint256 amount);
    event InvoiceCancelled(uint256 indexed id);

    error NotSeller();
    error NotPayer();
    error WrongStatus(Status expected, Status actual);
    error ZeroAmount();
    error PastDueDate();
    error GraceNotElapsed();
    error TransferFailed();

    constructor(address token_) {
        token = IERC20(token_);
    }

    /// @notice Seller creates an invoice for a specific payer.
    /// @param payer The address expected to pay (confirmation of payee).
    /// @param amount Amount in the token's smallest unit (tUSD8: 6 decimals).
    /// @param dueAt Unix timestamp the invoice is due.
    function createInvoice(address payer, uint256 amount, uint256 dueAt, string calldata memo)
        external
        returns (uint256 id)
    {
        if (amount == 0) revert ZeroAmount();
        if (dueAt <= block.timestamp) revert PastDueDate();
        id = nextInvoiceId++;
        invoices[id] = Invoice({
            seller: msg.sender,
            payer: payer,
            amount: amount,
            dueAt: dueAt,
            status: Status.Open,
            memo: memo
        });
        emit InvoiceCreated(id, msg.sender, payer, amount, dueAt);
    }

    /// @notice Payer funds the invoice; tokens are held in escrow.
    function payInvoice(uint256 id) external {
        Invoice storage inv = invoices[id];
        if (inv.status != Status.Open) revert WrongStatus(Status.Open, inv.status);
        if (msg.sender != inv.payer) revert NotPayer();
        inv.status = Status.Paid;
        if (!token.transferFrom(msg.sender, address(this), inv.amount)) revert TransferFailed();
        emit InvoicePaid(id, msg.sender, inv.amount);
    }

    /// @notice Seller withdraws the escrowed payment.
    function release(uint256 id) external {
        Invoice storage inv = invoices[id];
        if (inv.status != Status.Paid) revert WrongStatus(Status.Paid, inv.status);
        if (msg.sender != inv.seller) revert NotSeller();
        inv.status = Status.Released;
        if (!token.transfer(inv.seller, inv.amount)) revert TransferFailed();
        emit InvoiceReleased(id, inv.seller, inv.amount);
    }

    /// @notice Seller returns the escrowed payment to the payer.
    function refund(uint256 id) external {
        Invoice storage inv = invoices[id];
        if (inv.status != Status.Paid) revert WrongStatus(Status.Paid, inv.status);
        if (msg.sender != inv.seller) revert NotSeller();
        inv.status = Status.Refunded;
        if (!token.transfer(inv.payer, inv.amount)) revert TransferFailed();
        emit InvoiceRefunded(id, inv.payer, inv.amount);
    }

    /// @notice Payer reclaims escrow if the seller never releases after due + grace.
    function timeoutRefund(uint256 id) external {
        Invoice storage inv = invoices[id];
        if (inv.status != Status.Paid) revert WrongStatus(Status.Paid, inv.status);
        if (msg.sender != inv.payer) revert NotPayer();
        if (block.timestamp < inv.dueAt + GRACE) revert GraceNotElapsed();
        inv.status = Status.Refunded;
        if (!token.transfer(inv.payer, inv.amount)) revert TransferFailed();
        emit InvoiceRefunded(id, inv.payer, inv.amount);
    }

    /// @notice Seller cancels an unpaid invoice.
    function cancelInvoice(uint256 id) external {
        Invoice storage inv = invoices[id];
        if (inv.status != Status.Open) revert WrongStatus(Status.Open, inv.status);
        if (msg.sender != inv.seller) revert NotSeller();
        inv.status = Status.Cancelled;
        emit InvoiceCancelled(id);
    }
}
