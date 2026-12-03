-- Collection (money receipt) tables for holding tax
-- holding_collection        : one row per receipt
-- holding_collection_detail : which bill rows (fiscal year x quarter x tax) the receipt paid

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

-- What is paid on each bill row (cancelled receipts excluded) - use this instead of trusting a stored xpaid
create or replace view v_holding_bill_paid as
select b.zid, b.xbillno, b.xfyear, b.xquarter, b.xtaxtype, b.xlinetype,
       b.xamount,
       coalesce(sum(cd.xamount) filter (where c.xstatus = 'Posted'), 0)            as paid_amount,
       b.xamount - coalesce(sum(cd.xamount) filter (where c.xstatus = 'Posted'), 0) as balance
from holding_bill_detail b
left join holding_collection_detail cd
       on cd.zid = b.zid and cd.xbillno = b.xbillno and cd.xfyear = b.xfyear
      and cd.xquarter = b.xquarter and cd.xtaxtype = b.xtaxtype
left join holding_collection c on c.zid = cd.zid and c.xreceiptno = cd.xreceiptno
group by b.zid, b.xbillno, b.xfyear, b.xquarter, b.xtaxtype, b.xlinetype, b.xamount;


-- =====================================================================
-- Sample: Md. Rafiqul Islam pays arrears + Q1-Q2 of bill HB-2627-00012 (117,500.00) by bKash
-- =====================================================================
begin;

insert into holding_collection (zid, xreceiptno, xbillno, xtaxcode, xdate, xupto_quarter,
                                xcurrent, xrebate, xarrear, xsurcharge, xtotal, xpaymode, xtrnref, zemail)
select 10, 'RC-2627-00001', 'HB-2627-00012', '01-002-0045-00', '2026-11-20', 2,
       sum(xamount)    filter (where xlinetype = 'Current'),
       sum(xrebate)    filter (where xlinetype = 'Current'),
       sum(xamount)    filter (where xlinetype = 'Arrear'),
       sum(xsurcharge) filter (where xlinetype = 'Arrear'),
       sum(xamount - xrebate + xsurcharge),
       'bKash', 'BK8X2K4M9Q', 'collector@kcc.com'
from holding_bill_detail
where zid = 10 and xbillno = 'HB-2627-00012' and xstatus = 'Due'
  and (xlinetype = 'Arrear' or xquarter <= 2);

insert into holding_collection_detail (zid, xreceiptno, xbillno, xfyear, xquarter, xtaxtype, xlinetype,
                                       xamount, xrebate, xsurcharge, xtotal)
select zid, 'RC-2627-00001', xbillno, xfyear, xquarter, xtaxtype, xlinetype,
       xamount, xrebate, xsurcharge, xamount - xrebate + xsurcharge
from holding_bill_detail
where zid = 10 and xbillno = 'HB-2627-00012' and xstatus = 'Due'
  and (xlinetype = 'Arrear' or xquarter <= 2);

update holding_bill_detail b
set xpaid = cd.xamount, xstatus = 'Paid', zutime = localtimestamp
from holding_collection_detail cd
where cd.zid = b.zid and cd.xreceiptno = 'RC-2627-00001' and cd.xbillno = b.xbillno
  and cd.xfyear = b.xfyear and cd.xquarter = b.xquarter and cd.xtaxtype = b.xtaxtype;

update holding_bill set xstatus = 'Partial', zutime = localtimestamp
where zid = 10 and xbillno = 'HB-2627-00012';

commit;

-- =====================================================================
-- Sample: Nasrin Akter's Q1 (bill HB-2627-00013), already marked paid in the bill sample, 4,800.00 cash
-- =====================================================================
begin;

insert into holding_collection (zid, xreceiptno, xbillno, xtaxcode, xdate, xupto_quarter,
                                xcurrent, xrebate, xarrear, xsurcharge, xtotal, xpaymode, zemail)
values (10, 'RC-2627-00002', 'HB-2627-00013', '01-002-0046-00', '2026-08-10', 1,
        4800.00, 0, 0, 0, 4800.00, 'Cash', 'collector@kcc.com');

insert into holding_collection_detail (zid, xreceiptno, xbillno, xfyear, xquarter, xtaxtype, xlinetype,
                                       xamount, xrebate, xsurcharge, xtotal)
values (10, 'RC-2627-00002', 'HB-2627-00013', '2026-2027', 1, 'HOLDING',     'Current', 2100.00, 0, 0, 2100.00),
       (10, 'RC-2627-00002', 'HB-2627-00013', '2026-2027', 1, 'CONSERVANCY', 'Current', 1800.00, 0, 0, 1800.00),
       (10, 'RC-2627-00002', 'HB-2627-00013', '2026-2027', 1, 'LIGHTING',    'Current',  900.00, 0, 0,  900.00);

commit;


-- =====================================================================
-- Reports
-- =====================================================================
-- Daily collection by tax head (each head goes to its own account)
select c.xdate, cd.xtaxtype,
       sum(cd.xamount) filter (where cd.xlinetype = 'Current') as current_tax,
       sum(cd.xamount) filter (where cd.xlinetype = 'Arrear')  as arrear_tax,
       sum(cd.xrebate)    as rebate,
       sum(cd.xsurcharge) as surcharge,
       sum(cd.xtotal)     as collected
from holding_collection c
join holding_collection_detail cd on cd.zid = c.zid and cd.xreceiptno = c.xreceiptno
where c.zid = 10 and c.xstatus = 'Posted' and c.xdate between '2026-07-01' and '2027-06-30'
group by rollup (c.xdate, cd.xtaxtype)
order by c.xdate, cd.xtaxtype;

-- Remaining balance on a bill
select xbillno, sum(xamount) as billed, sum(paid_amount) as paid, sum(balance) as balance
from v_holding_bill_paid
where zid = 10
group by xbillno;
