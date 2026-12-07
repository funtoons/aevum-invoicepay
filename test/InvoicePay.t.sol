// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import "../src/InvoicePay.sol";

contract MockUSD is IERC20 {
    mapping(address => uint256) public override balanceOf;
    mapping(address => mapping(address => uint256)) public override allowance;
    uint256 public totalSupply;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
        totalSupply += amount;
    }

    function transfer(address to, uint256 amount) external override returns (bool) {
        require(balanceOf[msg.sender] >= amount, "insufficient");
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external override returns (bool) {
        require(balanceOf[from] >= amount, "insufficient");
        require(allowance[from][msg.sender] >= amount, "allowance");
        allowance[from][msg.sender] -= amount;
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        return true;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        return true;
    }
}

contract InvoicePayTest is Test {
    InvoicePay public pay;
    MockUSD public usd;
    address seller = address(0xA11CE);
    address payer = address(0xB0B);
    address stranger = address(0x5EED);
    uint256 constant AMOUNT = 100_000_000; // 100 tUSD8 (6 decimals)

    function setUp() public {
        usd = new MockUSD();
        pay = new InvoicePay(address(usd));
        usd.mint(payer, 1_000_000_000);
        vm.prank(payer);
        usd.approve(address(pay), type(uint256).max);
    }


    function _status(uint256 id) internal view returns (InvoicePay.Status) {
        (,,,, InvoicePay.Status st,) = pay.invoices(id);
        return st;
    }

    function _create() internal returns (uint256 id) {
        vm.prank(seller);
        id = pay.createInvoice(payer, AMOUNT, block.timestamp + 1 days, "Design work - Nov invoice");
    }

    function testCreateAndPayAndRelease() public {
        uint256 id = _create();
        (address s, address p, uint256 amt, uint256 due, InvoicePay.Status st, string memory memo) =
            pay.invoices(id);
        assertEq(s, seller);
        assertEq(p, payer);
        assertEq(amt, AMOUNT);
        assertEq(uint256(st), uint256(InvoicePay.Status.Open));
        assertEq(memo, "Design work - Nov invoice");
        assertGt(due, block.timestamp);

        vm.prank(payer);
        pay.payInvoice(id);
        assertEq(uint256(_status(id)), uint256(InvoicePay.Status.Paid));
        assertEq(usd.balanceOf(address(pay)), AMOUNT);

        vm.prank(seller);
        pay.release(id);
        assertEq(uint256(_status(id)), uint256(InvoicePay.Status.Released));
        assertEq(usd.balanceOf(seller), AMOUNT);
        assertEq(usd.balanceOf(address(pay)), 0);
    }

    function testOnlyDesignatedPayerCanPay() public {
        uint256 id = _create();
        vm.prank(stranger);
        vm.expectRevert(InvoicePay.NotPayer.selector);
        pay.payInvoice(id);
    }

    function testDoublePayReverts() public {
        uint256 id = _create();
        vm.prank(payer);
        pay.payInvoice(id);
        vm.prank(payer);
        vm.expectRevert(
            abi.encodeWithSelector(
                InvoicePay.WrongStatus.selector, InvoicePay.Status.Open, InvoicePay.Status.Paid
            )
        );
        pay.payInvoice(id);
    }

    function testOnlySellerCanRelease() public {
        uint256 id = _create();
        vm.prank(payer);
        pay.payInvoice(id);
        vm.prank(payer);
        vm.expectRevert(InvoicePay.NotSeller.selector);
        pay.release(id);
    }

    function testSellerRefund() public {
        uint256 id = _create();
        vm.prank(payer);
        pay.payInvoice(id);
        uint256 before = usd.balanceOf(payer);
        vm.prank(seller);
        pay.refund(id);
        assertEq(uint256(_status(id)), uint256(InvoicePay.Status.Refunded));
        assertEq(usd.balanceOf(payer), before + AMOUNT);
    }

    function testCancelUnpaidOnly() public {
        uint256 id = _create();
        vm.prank(seller);
        pay.cancelInvoice(id);
        assertEq(uint256(_status(id)), uint256(InvoicePay.Status.Cancelled));
        vm.prank(payer);
        vm.expectRevert(
            abi.encodeWithSelector(
                InvoicePay.WrongStatus.selector, InvoicePay.Status.Open, InvoicePay.Status.Cancelled
            )
        );
        pay.payInvoice(id);
    }

    function testTimeoutRefundAfterGrace() public {
        uint256 id = _create();
        vm.prank(payer);
        pay.payInvoice(id);
        // Before grace ends: revert.
        vm.warp(block.timestamp + 1 days + 6 days);
        vm.prank(payer);
        vm.expectRevert(InvoicePay.GraceNotElapsed.selector);
        pay.timeoutRefund(id);
        // After due + 7 days: payer reclaims.
        vm.warp(block.timestamp + 2 days);
        uint256 before = usd.balanceOf(payer);
        vm.prank(payer);
        pay.timeoutRefund(id);
        assertEq(usd.balanceOf(payer), before + AMOUNT);
        assertEq(uint256(_status(id)), uint256(InvoicePay.Status.Refunded));
    }

    function testZeroAmountAndPastDueRevert() public {
        vm.prank(seller);
        vm.expectRevert(InvoicePay.ZeroAmount.selector);
        pay.createInvoice(payer, 0, block.timestamp + 1 days, "");
        vm.prank(seller);
        vm.expectRevert(InvoicePay.PastDueDate.selector);
        pay.createInvoice(payer, AMOUNT, block.timestamp, "");
    }

    function testReleaseAfterRefundReverts() public {
        uint256 id = _create();
        vm.prank(payer);
        pay.payInvoice(id);
        vm.prank(seller);
        pay.refund(id);
        vm.prank(seller);
        vm.expectRevert(
            abi.encodeWithSelector(
                InvoicePay.WrongStatus.selector, InvoicePay.Status.Paid, InvoicePay.Status.Refunded
            )
        );
        pay.release(id);
    }
}
