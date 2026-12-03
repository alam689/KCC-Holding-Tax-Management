# Holding Tax: Collection, Bill Revise, Partial Bill and Due Adjustment

Design notes for the HTMS holding tax tables:

- **Part 1:** the collection (money receipt) tables.
- **Part 2:** Holding Bill Revise, Partial Holding Bill and Due Bill Adjustment.

Full, tested SQL is in the project:

| File | Contents |
|---|---|
| `sql/holding_bill_sample.sql` | Bill sample data (bills HB-2627-00012 and HB-2627-00013) |
| `sql/holding_collection.sql` | Collection tables, the paid view, samples and reports |
| `sql/holding_bill_revise_partial_adjust.sql` | Revise, partial bill, partial payment and adjustment |

Run them in that order. Each script was tested in a scratch database and rolled back.

---

# Part 1: Collection tables

## Is a collection table required?

**Yes.** The bill shows what is **owed**; the collection shows what was **paid**: who paid, how much, when, how, and which quarters and taxes it cleared. Without it you cannot produce receipts, collection reports, cash closing, or the arrears for next year's bill.

There are two tables, mirroring the bill tables:

- **`holding_collection`**: one row per money receipt.
- **`holding_collection_detail`**: which bill rows (fiscal year × quarter × tax) the receipt paid.

## Why it is needed

1. **Receipts:** every payment needs a receipt number, date, payment method and collector, so it can be printed and audited.
2. **Tax-head accounting:** holding tax, conservancy and lighting usually go to different accounts. The detail table splits every receipt by tax.
3. **Arrears for next year:** unpaid bill rows are the ones with no posted collection, so next year's bill can carry them forward correctly.
4. **Cancellations:** a wrong receipt is marked `Cancelled` with a reason, not deleted. The audit trail stays, and the amount stops counting as paid.
5. **Actual rebate given:** the rebate on the bill is only what the taxpayer *can* get. The collection records the rebate they *actually* got when they paid.

## `holding_collection`: one row per receipt

| Field | Purpose |
|---|---|
| `xreceiptno` (PK with `zid`) | Receipt number, such as `RC-2627-00001` |
| `xbillno`, `xtaxcode` | Bill and holding paid |
| `xdate`, `xupto_quarter` | Payment date and option chosen (0 = arrears only, 1–4 = up to that quarter) |
| `xcurrent`, `xrebate`, `xarrear`, `xsurcharge`, `xtotal` | The same five lines as the bill's bottom grid |
| `xpaymode`, `xbank`, `xtrnref` | Cash, Bank, Cheque, bKash, Nagad, Rocket or Online, plus a transaction reference |
| `xstatus`, `xcancel_*` | Posted or Cancelled, with a reason and who cancelled it |
| `zemail` | Collector |

## `holding_collection_detail`: which bill rows the receipt paid

PK `(zid, xreceiptno, xfyear, xquarter, xtaxtype)`, with a foreign key to the exact `holding_bill_detail` row, so it can't pay a quarter that wasn't billed.

## Constraints that protect the money

- **The total must add up:** `xtotal = xcurrent − xrebate + xarrear + xsurcharge`. In testing, 100 − 0 = 99 was rejected.
- **Non-cash payments need a reference.** A bKash payment without a transaction ID was rejected.
- **A cancelled receipt needs a reason and a time.**
- **Rebate can't exceed the amount**, and no amount can be negative.

## Sample results

| Receipt | Bill | Paid | Bill rows cleared |
|---|---|---|---|
| `RC-2627-00001` | 00012, Md. Rafiqul Islam | **117,500.00** by bKash: arrears + Q1–Q2 | 27 (21 arrears + 6 current) |
| `RC-2627-00002` | 00013, Nasrin Akter | **4,800.00** cash for Q1 | 3 |

The remaining balances are **23,500** on bill 00012 (Q3–Q4) and **14,400** on bill 00013 (Q2–Q4).

## What `sql/holding_collection.sql` also includes

- **`v_holding_bill_paid` view:** paid and balance for every bill row, counting only posted receipts. It's calculated from collections, so it can never go out of sync. Treat `xpaid` on `holding_bill_detail` as a quick copy and the view as the source of truth.
- **Daily collection report by tax head:** current, arrears, rebate and surcharge, with subtotals by day.
- **Remaining balance per bill.**

## Do you need anything more?

These two tables are enough to collect tax and report on it. Add more tables later only if KCC needs:
- receipt books and counters (manual receipt series),
- daily cash closing and bank deposits,
- reconciliation against bank or bKash statements.

## DDL

```sql
create table holding_collection
(
    zid             integer        not null
        constraint fk_holding_collection_zbusiness references zbusiness on delete restrict,
    xreceiptno      varchar(30)    not null,
    xbillno         varchar(30)    not null,
    xtaxcode        varchar(20)    not null,
    xdate           date           default current_date not null,
    xupto_quarter   smallint       not null
        constraint ck_holding_collection_upto check (xupto_quarter between 0 and 4),   -- 0 = arrears only
    xcurrent        numeric(14, 2) default 0 not null,
    xrebate         numeric(14, 2) default 0 not null,
    xarrear         numeric(14, 2) default 0 not null,
    xsurcharge      numeric(14, 2) default 0 not null,
    xtotal          numeric(14, 2) not null,
    xpaymode        varchar(20)    default 'Cash' not null
        constraint ck_holding_collection_paymode check (xpaymode in ('Cash', 'Bank', 'Cheque', 'bKash', 'Nagad', 'Rocket', 'Online')),
    xbank           varchar(100),
    xtrnref         varchar(50),
    xstatus         varchar(20)    default 'Posted' not null
        constraint ck_holding_collection_status check (xstatus in ('Posted', 'Cancelled')),
    xcancel_reason  varchar(250),
    xcancel_by      varchar(100),
    xcancel_time    timestamp(6),
    ztime           timestamp(6)   default localtimestamp not null,
    zutime          timestamp(6)   default localtimestamp not null,
    zemail          varchar(100),                                     -- collector

    constraint pk_holding_collection primary key (zid, xreceiptno),
    constraint fk_holding_collection_bill
        foreign key (zid, xbillno) references holding_bill (zid, xbillno) on delete restrict,
    constraint ck_holding_collection_amounts check (
        xcurrent >= 0 and xrebate >= 0 and xarrear >= 0 and xsurcharge >= 0 and xrebate <= xcurrent),
    constraint ck_holding_collection_total check (xtotal = xcurrent - xrebate + xarrear + xsurcharge),
    constraint ck_holding_collection_ref check (xpaymode = 'Cash' or xtrnref is not null),
    constraint ck_holding_collection_cancel check (
        (xstatus = 'Posted' and xcancel_time is null) or (xstatus = 'Cancelled' and xcancel_time is not null and xcancel_reason is not null))
);

create index ix_holding_collection_date    on holding_collection (zid, xdate);
create index ix_holding_collection_taxcode on holding_collection (zid, xtaxcode);
create index ix_holding_collection_bill    on holding_collection (zid, xbillno);

create table holding_collection_detail
(
    zid             integer        not null,
    xreceiptno      varchar(30)    not null,
    xbillno         varchar(30)    not null,
    xfyear          varchar(9)     not null,
    xquarter        smallint       not null,
    xtaxtype        varchar(20)    not null,
    xlinetype       varchar(10)    not null
        constraint ck_holding_collection_detail_linetype check (xlinetype in ('Current', 'Arrear')),
    xamount         numeric(14, 2) not null
        constraint ck_holding_collection_detail_amount check (xamount >= 0),
    xrebate         numeric(14, 2) default 0 not null
        constraint ck_holding_collection_detail_rebate check (xrebate >= 0 and xrebate <= xamount),
    xsurcharge      numeric(14, 2) default 0 not null
        constraint ck_holding_collection_detail_surcharge check (xsurcharge >= 0),
    xtotal          numeric(14, 2) not null,

    constraint pk_holding_collection_detail primary key (zid, xreceiptno, xfyear, xquarter, xtaxtype),
    constraint fk_holding_collection_detail_receipt
        foreign key (zid, xreceiptno) references holding_collection (zid, xreceiptno) on delete cascade,
    constraint fk_holding_collection_detail_billline
        foreign key (zid, xbillno, xfyear, xquarter, xtaxtype)
        references holding_bill_detail (zid, xbillno, xfyear, xquarter, xtaxtype) on delete restrict,
    constraint ck_holding_collection_detail_total check (xtotal = xamount - xrebate + xsurcharge)
);
```

---

# Part 2: Holding Bill Revise, Partial Holding Bill, Due Bill Adjustment

All three are handled by one rule: **never edit or delete a bill row that money or history depends on.** You add a new version, a new entry or a new payment instead, so totals and audit trails always add up.

## 1. Holding Bill Revise

**When:** an appeal or reassessment changes the annual value, or there was a data-entry mistake.

**How:**
1. Rows already paid **stay on the old bill**, so their receipts remain valid.
2. Unpaid rows of the old bill, and the old bill itself, are set to `Revised`, not deleted.
3. A **new version** is created, such as `HB-2627-00013-R1`, with `xrevno = 1`, `xparent_billno` pointing to the old bill, and a required `xrevise_reason`. It bills only the unpaid quarters at the new value.
4. If a paid quarter was charged too much, the difference becomes a **credit adjustment** on the new version (see 3).

**Sample:** Nasrin's appeal cut her annual value from 120,000 to 100,000. Q1 was paid at 4,800 under the old value. Q2–Q4 are rebilled at 4,000 each (12,000 in total). The 800 overpaid on Q1 is credited, leaving **11,200 due**.

## 2. Partial Holding Bill

**Partial bill period:** a new building, demolition or change of use mid-year means only some quarters are taxed. The bill header gets `xbilltype = 'Partial'` and `xfrom_quarter` / `xto_quarter`. Rows are created only for those quarters.
- **Sample:** Abdul Karim's building was finished in December, so his bill covers **Q3–Q4 only**: 10,000.

**Partial payment:** the taxpayer pays less than a full quarter. The money is allocated in a fixed order: oldest year first, then quarter, then Holding → Conservancy → Lighting. Any row only partly covered is marked `Partial`, and no rebate is given on a part payment.
- **Sample:** Rafiqul paid 10,000 toward Q3 (11,750 due). Holding (5,140.63) and conservancy (4,406.25) are fully paid, lighting gets **453.12** of 2,203.12, and 1,750 is still due.

## 3. Due Bill Adjustment

**When:** a waiver by the Mayor or a committee, a surcharge waiver, a correction, a credit from a revision, a write-off, or a court order.

**How:** a new table, `holding_bill_adjustment`, holds one entry per bill row (quarter × tax).

| Field | Meaning |
|---|---|
| `xadjtype` | Waiver, SurchargeWaiver, Correction, Credit, WriteOff or CourtOrder |
| `xamount`, `xsurcharge` | A positive value reduces what's due; a negative value increases it (upward correction) |
| `xreason`, `xref` | Required reason, plus a memo or order number |
| `xstatus` | Draft → Approved / Rejected |
| `xrequested_by`, `xapproved_by` | **Different people are required.** The constraint rejects anyone approving their own adjustment. |

Only **approved** adjustments reduce the balance.

## Balance view

`v_holding_bill_balance` calculates, for every bill row, **billed − paid − approved adjustments**, for tax and surcharge separately. Use it for "what is still due" everywhere: bill screens, collection, next year's arrears. Don't rely on the stored `xpaid` column for this.

Results from the test run:

| Bill | Type | Status | Billed | Paid | Adjusted | Balance |
|---|---|---|---|---|---|---|
| HB-2627-00012 | Regular | Partial | 129,250 | 115,750 | 0 | **13,500** |
| HB-2627-00013 | Regular | Revised | 4,800 (paid part) | 4,800 | 0 | 0 |
| HB-2627-00013-R1 | Revised | Open | 12,000 | 0 | 800 | **11,200** |
| HB-2627-00014 | Partial | Open | 10,000 | 0 | 0 | **10,000** |

## Changes to existing tables

- **`holding_bill` gets new columns:** `xbilltype`, `xfrom_quarter`, `xto_quarter`, `xrevno`, `xparent_billno` and `xrevise_reason`.
- **Bill status gets a new value:** `Revised`.
- **The one-bill-per-holding-per-year rule changes.** It becomes a partial unique index that counts only **live** bills (not `Revised` or `Cancelled`), so old versions can sit beside the new one. A second live bill is still blocked.
- **`holding_bill_detail` status also gets `Revised`.**

## To confirm with KCC

- **Partial payments:** whether they're allowed at all, and whether the allocation order above is right.
- **Approvals:** who may approve each adjustment type, for example whether only the Mayor can approve a waiver or write-off. That approval rule can be added to the `ck_holding_bill_adjustment_approval` constraint or enforced through role permissions in the app.

## DDL

```sql
-- A. Changes to the bill tables
alter table holding_bill
    add column xbilltype      varchar(20) default 'Regular' not null
        constraint ck_holding_bill_type check (xbilltype in ('Regular', 'Partial', 'Revised', 'Supplementary')),
    add column xfrom_quarter  smallint    default 1 not null,
    add column xto_quarter    smallint    default 4 not null,
    add column xrevno         smallint    default 0 not null,
    add column xparent_billno varchar(30),
    add column xrevise_reason varchar(250),
    add constraint ck_holding_bill_quarters check (xfrom_quarter between 1 and 4 and xto_quarter between xfrom_quarter and 4),
    add constraint ck_holding_bill_revision check (
        (xrevno = 0 and xparent_billno is null) or (xrevno > 0 and xparent_billno is not null and xrevise_reason is not null)),
    add constraint fk_holding_bill_parent foreign key (zid, xparent_billno) references holding_bill (zid, xbillno) on delete restrict;

alter table holding_bill drop constraint ck_holding_bill_status;
alter table holding_bill add constraint ck_holding_bill_status
    check (xstatus in ('Open', 'Partial', 'Paid', 'Revised', 'Cancelled'));

alter table holding_bill drop constraint uq_holding_bill_year;
create unique index uq_holding_bill_year_live on holding_bill (zid, xtaxcode, xfyear)
    where xstatus not in ('Revised', 'Cancelled');

alter table holding_bill_detail drop constraint ck_holding_bill_detail_status;
alter table holding_bill_detail add constraint ck_holding_bill_detail_status
    check (xstatus in ('Due', 'Partial', 'Paid', 'Carried', 'Waived', 'Revised'));

-- B. Adjustment table
create table holding_bill_adjustment
(
    zid             integer        not null,
    xadjno          varchar(30)    not null,
    xbillno         varchar(30)    not null,
    xfyear          varchar(9)     not null,
    xquarter        smallint       not null,
    xtaxtype        varchar(20)    not null,
    xadjtype        varchar(20)    not null
        constraint ck_holding_bill_adjustment_type check (xadjtype in
            ('Waiver', 'SurchargeWaiver', 'Correction', 'Credit', 'WriteOff', 'CourtOrder')),
    xamount         numeric(14, 2) default 0 not null,   -- + reduces the tax due, - increases it
    xsurcharge      numeric(14, 2) default 0 not null,   -- + reduces the surcharge due
    xreason         varchar(250)   not null,
    xref            varchar(100),                         -- memo / order / court case no.
    xstatus         varchar(20)    default 'Draft' not null
        constraint ck_holding_bill_adjustment_status check (xstatus in ('Draft', 'Approved', 'Rejected', 'Cancelled')),
    xrequested_by   varchar(100)   not null,
    xapproved_by    varchar(100),
    xapproved_time  timestamp(6),
    ztime           timestamp(6)   default localtimestamp not null,
    zutime          timestamp(6)   default localtimestamp not null,
    zemail          varchar(100),

    constraint pk_holding_bill_adjustment primary key (zid, xadjno, xfyear, xquarter, xtaxtype),
    constraint fk_holding_bill_adjustment_billline
        foreign key (zid, xbillno, xfyear, xquarter, xtaxtype)
        references holding_bill_detail (zid, xbillno, xfyear, xquarter, xtaxtype) on delete restrict,
    constraint ck_holding_bill_adjustment_nonzero check (xamount <> 0 or xsurcharge <> 0),
    constraint ck_holding_bill_adjustment_approval check (
        (xstatus = 'Approved' and xapproved_by is not null and xapproved_time is not null and xapproved_by <> xrequested_by)
        or xstatus <> 'Approved')
);

create index ix_holding_bill_adjustment_bill on holding_bill_adjustment (zid, xbillno);

-- C. Balance per bill row = billed - paid - approved adjustments
create or replace view v_holding_bill_balance as
with paid as (
    select cd.zid, cd.xbillno, cd.xfyear, cd.xquarter, cd.xtaxtype,
           sum(cd.xamount) as paid_tax, sum(cd.xsurcharge) as paid_surcharge, sum(cd.xrebate) as rebate_given
    from holding_collection_detail cd
    join holding_collection c on c.zid = cd.zid and c.xreceiptno = cd.xreceiptno and c.xstatus = 'Posted'
    group by 1, 2, 3, 4, 5
), adj as (
    select zid, xbillno, xfyear, xquarter, xtaxtype, sum(xamount) as adj_tax, sum(xsurcharge) as adj_surcharge
    from holding_bill_adjustment where xstatus = 'Approved'
    group by 1, 2, 3, 4, 5
)
select b.zid, b.xbillno, b.xfyear, b.xquarter, b.xtaxtype, b.xlinetype, b.xstatus,
       b.xamount, b.xsurcharge,
       coalesce(p.paid_tax, 0)        as paid_tax,
       coalesce(p.rebate_given, 0)    as rebate_given,
       coalesce(a.adj_tax, 0)         as adj_tax,
       -- paid_tax is the tax settled (cash + rebate given), so the rebate is not subtracted again
       b.xamount - coalesce(p.paid_tax, 0) - coalesce(a.adj_tax, 0)                as tax_balance,
       b.xsurcharge - coalesce(p.paid_surcharge, 0) - coalesce(a.adj_surcharge, 0) as surcharge_balance
from holding_bill_detail b
left join paid p using (zid, xbillno, xfyear, xquarter, xtaxtype)
left join adj  a using (zid, xbillno, xfyear, xquarter, xtaxtype);
```

### Partial payment allocation (oldest first)

```sql
-- Allocate a payment of 10,000 to bill HB-2627-00012
insert into holding_collection_detail (zid, xreceiptno, xbillno, xfyear, xquarter, xtaxtype, xlinetype,
                                       xamount, xrebate, xsurcharge, xtotal)
with due as (
    select zid, xbillno, xfyear, xquarter, xtaxtype, xlinetype, tax_balance,
           sum(tax_balance) over (order by xfyear, xquarter,
               case xtaxtype when 'HOLDING' then 1 when 'CONSERVANCY' then 2 when 'LIGHTING' then 3 else 4 end) as running
    from v_holding_bill_balance
    where zid = 10 and xbillno = 'HB-2627-00012' and tax_balance > 0
)
select zid, 'RC-2627-00003', xbillno, xfyear, xquarter, xtaxtype, xlinetype,
       least(tax_balance, 10000.00 - (running - tax_balance)), 0, 0,
       least(tax_balance, 10000.00 - (running - tax_balance))
from due
where running - tax_balance < 10000.00;
```
