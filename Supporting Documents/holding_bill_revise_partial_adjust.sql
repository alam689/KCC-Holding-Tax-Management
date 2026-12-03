-- Holding Bill Revise / Partial Holding Bill / Due Bill Adjustment
-- Builds on: holding_bill, holding_bill_detail, holding_collection, holding_collection_detail
-- Rule for all three: never edit or delete a bill row that money or history depends on.
-- Revise  = replace the unpaid part with a new bill version.
-- Partial = a bill (or payment) that covers only some quarters / part of a quarter.
-- Adjust  = an approved +/- entry against a bill row (waiver, correction, credit, write-off).

-- =====================================================================
-- A. Changes to the existing bill tables
-- =====================================================================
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

-- 'Revised' = replaced by a newer version
alter table holding_bill drop constraint ck_holding_bill_status;
alter table holding_bill add constraint ck_holding_bill_status
    check (xstatus in ('Open', 'Partial', 'Paid', 'Revised', 'Cancelled'));

-- One live bill per holding per year; revised/cancelled versions are kept beside it
alter table holding_bill drop constraint uq_holding_bill_year;
create unique index uq_holding_bill_year_live on holding_bill (zid, xtaxcode, xfyear)
    where xstatus not in ('Revised', 'Cancelled');

alter table holding_bill_detail drop constraint ck_holding_bill_detail_status;
alter table holding_bill_detail add constraint ck_holding_bill_detail_status
    check (xstatus in ('Due', 'Partial', 'Paid', 'Carried', 'Waived', 'Revised'));

-- =====================================================================
-- B. Adjustment table (Due Bill Adjustment)
-- =====================================================================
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
    xamount         numeric(14, 2) default 0 not null,   -- + reduces the tax due, - increases it (upward correction)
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

-- =====================================================================
-- C. Balance per bill row = billed - paid - approved adjustments
-- =====================================================================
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
       b.xamount - coalesce(p.paid_tax, 0) - coalesce(p.rebate_given, 0) - coalesce(a.adj_tax, 0) as tax_balance,
       b.xsurcharge - coalesce(p.paid_surcharge, 0) - coalesce(a.adj_surcharge, 0)                as surcharge_balance
from holding_bill_detail b
left join paid p using (zid, xbillno, xfyear, xquarter, xtaxtype)
left join adj  a using (zid, xbillno, xfyear, xquarter, xtaxtype);


-- =====================================================================
-- D1. HOLDING BILL REVISE
-- Nasrin Akter (bill HB-2627-00013) won an appeal: annual value 120,000 -> 100,000 for the whole year.
-- Q1 is already paid at the old value (4,800). Q2-Q4 are re-billed at the new value (4,000 a quarter),
-- and the Q1 overpayment (800) becomes a credit on the revised bill's Q2.
-- =====================================================================
begin;

insert into holding_assessments (zid, xtaxcode, xassesid, xholdid, xarea_size, xdate, xassessed_by, xassessed_date,
                                 xeffective_date, xfinal_amount, xyearly_tax, xquarterly_tax,
                                 xholding_tax, xconservancy_tax, xlighting_tax, ztime, zutime, is_active)
values (10, '01-002-0046-00', 'AS-2627-0003', 46, 1200, '2026-10-05', 'assessor@kcc.com', '2026-10-05', '2026-07-01',
        16000, 16000, 4000, 7000, 6000, 3000, localtimestamp, localtimestamp, true);
update holding_assessments set is_active = false where zid = 10 and xassesid = 'AS-2627-0002';

-- old version: unpaid rows and the header become 'Revised' (kept for history)
update holding_bill_detail set xstatus = 'Revised', zutime = localtimestamp
where zid = 10 and xbillno = 'HB-2627-00013' and xstatus = 'Due';
update holding_bill set xstatus = 'Revised', zutime = localtimestamp
where zid = 10 and xbillno = 'HB-2627-00013';

-- new version R1
insert into holding_bill (zid, xbillno, xtaxcode, xassesid, xfyear, xannual_value, xbilldate, xduedate, xstatus,
                          xbilltype, xfrom_quarter, xto_quarter, xrevno, xparent_billno, xrevise_reason, zemail)
values (10, 'HB-2627-00013-R1', '01-002-0046-00', 'AS-2627-0003', '2026-2027', 100000, '2026-10-05', '2026-12-31', 'Open',
        'Revised', 2, 4, 1, 'HB-2627-00013', 'Appeal order 14/2026: annual value reduced to 100,000', 'alam@kcc.com');

insert into holding_bill_detail (zid, xbillno, xfyear, xquarter, xtaxtype, xlinetype, xrate, xamount, xrebate, xsurcharge, xpaid, xstatus)
select 10, 'HB-2627-00013-R1', '2026-2027', q, t.xtaxtype, 'Current', t.xrate,
       round(100000 * t.xrate / 100 / 4, 2),
       round(round(100000 * t.xrate / 100 / 4, 2) * case q when 2 then 0.05 when 3 then 0.10 when 4 then 0.075 else 0 end, 2),
       0, 0, 'Due'
from (values ('HOLDING', 7.0), ('CONSERVANCY', 6.0), ('LIGHTING', 3.0)) as t(xtaxtype, xrate)
cross join generate_series(2, 4) as q;

-- Q1 overpaid at the old value: 4,800 - 4,000 = 800, credited against Q2 of the new version (needs approval)
insert into holding_bill_adjustment (zid, xadjno, xbillno, xfyear, xquarter, xtaxtype, xadjtype, xamount,
                                     xreason, xref, xstatus, xrequested_by, xapproved_by, xapproved_time)
values (10, 'ADJ-2627-0001', 'HB-2627-00013-R1', '2026-2027', 2, 'HOLDING',     'Credit', 350.00,
        'Q1 overpaid at old annual value (2,100 - 1,750)', 'Appeal 14/2026', 'Approved', 'alam@kcc.com', 'assessor@kcc.com', localtimestamp),
       (10, 'ADJ-2627-0001', 'HB-2627-00013-R1', '2026-2027', 2, 'CONSERVANCY', 'Credit', 300.00,
        'Q1 overpaid at old annual value (1,800 - 1,500)', 'Appeal 14/2026', 'Approved', 'alam@kcc.com', 'assessor@kcc.com', localtimestamp),
       (10, 'ADJ-2627-0001', 'HB-2627-00013-R1', '2026-2027', 2, 'LIGHTING',    'Credit', 150.00,
        'Q1 overpaid at old annual value (900 - 750)', 'Appeal 14/2026', 'Approved', 'alam@kcc.com', 'assessor@kcc.com', localtimestamp);

commit;


-- =====================================================================
-- D2. PARTIAL HOLDING BILL
-- Abdul Karim's building was completed in December, so the holding is taxed only from Q3.
-- The bill covers Q3-Q4 only (xbilltype 'Partial', quarters 3..4).
-- =====================================================================
begin;

insert into holding_taxpayer (zid, xtaxcode, xoldtaxcode, xthanaid, xwardid, xroadid, xholdid, xholdext,
                              xbuilding_notfound, xroadname, xownername, xmobile, xannual_value, zemail)
values (10, '01-002-0047-00', null, null, 1, 2, 47, '00', true, 'Khan Jahan Ali Road', 'Abdul Karim', '01711000047', 125000, 'alam@kcc.com');

insert into holding_assessments (zid, xtaxcode, xassesid, xholdid, xarea_size, xdate, xassessed_by, xassessed_date,
                                 xeffective_date, xfinal_amount, xyearly_tax, xquarterly_tax,
                                 xholding_tax, xconservancy_tax, xlighting_tax, ztime, zutime, is_active)
values (10, '01-002-0047-00', 'AS-2627-0004', 47, 1500, '2026-12-20', 'assessor@kcc.com', '2026-12-20', '2027-01-01',
        10000, 20000, 5000, 8750, 7500, 3750, localtimestamp, localtimestamp, true);

insert into holding_bill (zid, xbillno, xtaxcode, xassesid, xfyear, xannual_value, xbilldate, xduedate, xstatus,
                          xbilltype, xfrom_quarter, xto_quarter, zemail)
values (10, 'HB-2627-00014', '01-002-0047-00', 'AS-2627-0004', '2026-2027', 125000, '2027-01-01', '2027-03-31', 'Open',
        'Partial', 3, 4, 'alam@kcc.com');

insert into holding_bill_detail (zid, xbillno, xfyear, xquarter, xtaxtype, xlinetype, xrate, xamount, xrebate, xsurcharge, xpaid, xstatus)
select 10, 'HB-2627-00014', '2026-2027', q, t.xtaxtype, 'Current', t.xrate,
       round(125000 * t.xrate / 100 / 4, 2),
       round(round(125000 * t.xrate / 100 / 4, 2) * case q when 3 then 0.10 when 4 then 0.075 else 0 end, 2),
       0, 0, 'Due'
from (values ('HOLDING', 7.0), ('CONSERVANCY', 6.0), ('LIGHTING', 3.0)) as t(xtaxtype, xrate)
cross join generate_series(3, 4) as q;

commit;


-- =====================================================================
-- D3. PARTIAL PAYMENT
-- Md. Rafiqul Islam pays 10,000 toward Q3 of bill HB-2627-00012 (11,750 due). No rebate on a part payment.
-- Allocation order: oldest year first, then quarter, then Holding -> Conservancy -> Lighting.
-- =====================================================================
begin;

insert into holding_collection (zid, xreceiptno, xbillno, xtaxcode, xdate, xupto_quarter,
                                xcurrent, xrebate, xarrear, xsurcharge, xtotal, xpaymode, zemail)
values (10, 'RC-2627-00003', 'HB-2627-00012', '01-002-0045-00', '2027-01-15', 3,
        10000.00, 0, 0, 0, 10000.00, 'Cash', 'collector@kcc.com');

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

update holding_bill_detail b
set xpaid = v.paid_tax,
    xstatus = case when v.tax_balance = 0 then 'Paid' else 'Partial' end,
    zutime = localtimestamp
from v_holding_bill_balance v
where v.zid = b.zid and v.xbillno = b.xbillno and v.xfyear = b.xfyear and v.xquarter = b.xquarter and v.xtaxtype = b.xtaxtype
  and b.zid = 10 and b.xbillno = 'HB-2627-00012' and v.paid_tax > 0;

commit;


-- =====================================================================
-- Checks
-- =====================================================================
-- Every version of a bill and what is still due
select h.xbillno, h.xbilltype, h.xrevno, h.xparent_billno, h.xstatus, h.xfrom_quarter || '-' || h.xto_quarter as quarters,
       sum(v.xamount) as billed, sum(v.paid_tax) as paid, sum(v.adj_tax) as adjusted, sum(v.tax_balance) as balance
from holding_bill h
join v_holding_bill_balance v on v.zid = h.zid and v.xbillno = h.xbillno and v.xstatus <> 'Revised'
where h.zid = 10
group by h.xbillno, h.xbilltype, h.xrevno, h.xparent_billno, h.xstatus, h.xfrom_quarter, h.xto_quarter
order by h.xbillno;
