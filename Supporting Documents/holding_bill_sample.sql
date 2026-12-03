-- Sample data for holding_bill / holding_bill_detail
-- Bill 1 reproduces the bill-detail screen (2026-2027, AV 293,750, arrears 82,250).
-- Bill 2 is a clean bill with no arrears and Q1 already paid.
-- Rates: Holding 7%, Conservancy 6%, Lighting 3%. Rebate: Q2 5%, Q3 10%, Q4 7.5%. Surcharge on arrears: 15%.
-- Assumes zbusiness zid = 10 exists. Run in one go; everything rolls back if any row fails.

begin;

-- ---------- Parent rows ----------
insert into holding_taxpayer (zid, xtaxcode, xoldtaxcode, xthanaid, xwardid, xroadid, xholdid, xholdext,
                              xbuilding_notfound, xroadname, xownername, xmobile, xannual_value, zemail)
values (10, '01-002-0045-00', null, null, 1, 2, 45, '00', true, 'Khan Jahan Ali Road', 'Md. Rafiqul Islam', '01711000045', 293750, 'alam@kcc.com'),
       (10, '01-002-0046-00', null, null, 1, 2, 46, '00', true, 'Khan Jahan Ali Road', 'Nasrin Akter',      '01711000046', 120000, 'alam@kcc.com');

insert into holding_assessments (zid, xtaxcode, xassesid, xholdid, xarea_size, xdate, xassessed_by, xassessed_date,
                                 xeffective_date, xfinal_amount, xyearly_tax, xquarterly_tax,
                                 xholding_tax, xconservancy_tax, xlighting_tax, ztime, zutime, is_active)
values (10, '01-002-0045-00', 'AS-2627-0001', 45, 2450, '2026-06-15', 'assessor@kcc.com', '2026-06-15', '2026-07-01',
        47000, 47000, 11750, 20562.50, 17625.00, 8812.50, localtimestamp, localtimestamp, true),
       (10, '01-002-0046-00', 'AS-2627-0002', 46, 1200, '2026-06-15', 'assessor@kcc.com', '2026-06-15', '2026-07-01',
        19200, 19200,  4800,  8400.00,  7200.00, 3600.00, localtimestamp, localtimestamp, true);

-- ---------- Bill headers ----------
insert into holding_bill (zid, xbillno, xtaxcode, xassesid, xfyear, xannual_value, xbilldate, xduedate, xstatus, zemail)
values (10, 'HB-2627-00012', '01-002-0045-00', 'AS-2627-0001', '2026-2027', 293750, '2026-07-01', '2026-09-30', 'Open',    'alam@kcc.com'),
       (10, 'HB-2627-00013', '01-002-0046-00', 'AS-2627-0002', '2026-2027', 120000, '2026-07-01', '2026-09-30', 'Partial', 'alam@kcc.com');

-- ---------- Bill 1: current year, 3 taxes x 4 quarters ----------
-- Holding 5140.625 and Lighting 2203.125 per quarter alternate their rounding so each tax totals exactly
-- and every quarter totals exactly 11,750.00.
insert into holding_bill_detail (zid, xbillno, xfyear, xquarter, xtaxtype, xlinetype, xrate, xamount, xrebate, xsurcharge, xpaid, xstatus)
values
 (10, 'HB-2627-00012', '2026-2027', 1, 'HOLDING',     'Current', 7, 5140.63,   0.00, 0, 0, 'Due'),
 (10, 'HB-2627-00012', '2026-2027', 1, 'CONSERVANCY', 'Current', 6, 4406.25,   0.00, 0, 0, 'Due'),
 (10, 'HB-2627-00012', '2026-2027', 1, 'LIGHTING',    'Current', 3, 2203.12,   0.00, 0, 0, 'Due'),
 (10, 'HB-2627-00012', '2026-2027', 2, 'HOLDING',     'Current', 7, 5140.62, 257.03, 0, 0, 'Due'),
 (10, 'HB-2627-00012', '2026-2027', 2, 'CONSERVANCY', 'Current', 6, 4406.25, 220.31, 0, 0, 'Due'),
 (10, 'HB-2627-00012', '2026-2027', 2, 'LIGHTING',    'Current', 3, 2203.13, 110.16, 0, 0, 'Due'),
 (10, 'HB-2627-00012', '2026-2027', 3, 'HOLDING',     'Current', 7, 5140.63, 514.06, 0, 0, 'Due'),
 (10, 'HB-2627-00012', '2026-2027', 3, 'CONSERVANCY', 'Current', 6, 4406.25, 440.63, 0, 0, 'Due'),
 (10, 'HB-2627-00012', '2026-2027', 3, 'LIGHTING',    'Current', 3, 2203.12, 220.31, 0, 0, 'Due'),
 (10, 'HB-2627-00012', '2026-2027', 4, 'HOLDING',     'Current', 7, 5140.62, 385.55, 0, 0, 'Due'),
 (10, 'HB-2627-00012', '2026-2027', 4, 'CONSERVANCY', 'Current', 6, 4406.25, 330.47, 0, 0, 'Due'),
 (10, 'HB-2627-00012', '2026-2027', 4, 'LIGHTING',    'Current', 3, 2203.13, 165.23, 0, 0, 'Due');

-- ---------- Bill 1: arrears, 7 unpaid quarters (2024-25 Q2-Q4, 2025-26 Q1-Q4), 15% surcharge ----------
insert into holding_bill_detail (zid, xbillno, xfyear, xquarter, xtaxtype, xlinetype, xrate, xamount, xrebate, xsurcharge, xpaid, xstatus)
values
 (10, 'HB-2627-00012', '2024-2025', 2, 'HOLDING',     'Arrear', 7, 5140.62, 0, 771.09, 0, 'Due'),
 (10, 'HB-2627-00012', '2024-2025', 2, 'CONSERVANCY', 'Arrear', 6, 4406.25, 0, 660.94, 0, 'Due'),
 (10, 'HB-2627-00012', '2024-2025', 2, 'LIGHTING',    'Arrear', 3, 2203.13, 0, 330.47, 0, 'Due'),
 (10, 'HB-2627-00012', '2024-2025', 3, 'HOLDING',     'Arrear', 7, 5140.63, 0, 771.09, 0, 'Due'),
 (10, 'HB-2627-00012', '2024-2025', 3, 'CONSERVANCY', 'Arrear', 6, 4406.25, 0, 660.94, 0, 'Due'),
 (10, 'HB-2627-00012', '2024-2025', 3, 'LIGHTING',    'Arrear', 3, 2203.12, 0, 330.47, 0, 'Due'),
 (10, 'HB-2627-00012', '2024-2025', 4, 'HOLDING',     'Arrear', 7, 5140.62, 0, 771.09, 0, 'Due'),
 (10, 'HB-2627-00012', '2024-2025', 4, 'CONSERVANCY', 'Arrear', 6, 4406.25, 0, 660.94, 0, 'Due'),
 (10, 'HB-2627-00012', '2024-2025', 4, 'LIGHTING',    'Arrear', 3, 2203.13, 0, 330.47, 0, 'Due'),
 (10, 'HB-2627-00012', '2025-2026', 1, 'HOLDING',     'Arrear', 7, 5140.63, 0, 771.09, 0, 'Due'),
 (10, 'HB-2627-00012', '2025-2026', 1, 'CONSERVANCY', 'Arrear', 6, 4406.25, 0, 660.94, 0, 'Due'),
 (10, 'HB-2627-00012', '2025-2026', 1, 'LIGHTING',    'Arrear', 3, 2203.12, 0, 330.47, 0, 'Due'),
 (10, 'HB-2627-00012', '2025-2026', 2, 'HOLDING',     'Arrear', 7, 5140.62, 0, 771.09, 0, 'Due'),
 (10, 'HB-2627-00012', '2025-2026', 2, 'CONSERVANCY', 'Arrear', 6, 4406.25, 0, 660.94, 0, 'Due'),
 (10, 'HB-2627-00012', '2025-2026', 2, 'LIGHTING',    'Arrear', 3, 2203.13, 0, 330.47, 0, 'Due'),
 (10, 'HB-2627-00012', '2025-2026', 3, 'HOLDING',     'Arrear', 7, 5140.63, 0, 771.09, 0, 'Due'),
 (10, 'HB-2627-00012', '2025-2026', 3, 'CONSERVANCY', 'Arrear', 6, 4406.25, 0, 660.94, 0, 'Due'),
 (10, 'HB-2627-00012', '2025-2026', 3, 'LIGHTING',    'Arrear', 3, 2203.12, 0, 330.47, 0, 'Due'),
 (10, 'HB-2627-00012', '2025-2026', 4, 'HOLDING',     'Arrear', 7, 5140.62, 0, 771.09, 0, 'Due'),
 (10, 'HB-2627-00012', '2025-2026', 4, 'CONSERVANCY', 'Arrear', 6, 4406.25, 0, 660.94, 0, 'Due'),
 (10, 'HB-2627-00012', '2025-2026', 4, 'LIGHTING',    'Arrear', 3, 2203.13, 0, 330.47, 0, 'Due');

-- ---------- Bill 2: AV 120,000, 4,800 per quarter, no arrears, Q1 paid ----------
insert into holding_bill_detail (zid, xbillno, xfyear, xquarter, xtaxtype, xlinetype, xrate, xamount, xrebate, xsurcharge, xpaid, xstatus)
values
 (10, 'HB-2627-00013', '2026-2027', 1, 'HOLDING',     'Current', 7, 2100.00,   0.00, 0, 2100.00, 'Paid'),
 (10, 'HB-2627-00013', '2026-2027', 1, 'CONSERVANCY', 'Current', 6, 1800.00,   0.00, 0, 1800.00, 'Paid'),
 (10, 'HB-2627-00013', '2026-2027', 1, 'LIGHTING',    'Current', 3,  900.00,   0.00, 0,  900.00, 'Paid'),
 (10, 'HB-2627-00013', '2026-2027', 2, 'HOLDING',     'Current', 7, 2100.00, 105.00, 0, 0, 'Due'),
 (10, 'HB-2627-00013', '2026-2027', 2, 'CONSERVANCY', 'Current', 6, 1800.00,  90.00, 0, 0, 'Due'),
 (10, 'HB-2627-00013', '2026-2027', 2, 'LIGHTING',    'Current', 3,  900.00,  45.00, 0, 0, 'Due'),
 (10, 'HB-2627-00013', '2026-2027', 3, 'HOLDING',     'Current', 7, 2100.00, 210.00, 0, 0, 'Due'),
 (10, 'HB-2627-00013', '2026-2027', 3, 'CONSERVANCY', 'Current', 6, 1800.00, 180.00, 0, 0, 'Due'),
 (10, 'HB-2627-00013', '2026-2027', 3, 'LIGHTING',    'Current', 3,  900.00,  90.00, 0, 0, 'Due'),
 (10, 'HB-2627-00013', '2026-2027', 4, 'HOLDING',     'Current', 7, 2100.00, 157.50, 0, 0, 'Due'),
 (10, 'HB-2627-00013', '2026-2027', 4, 'CONSERVANCY', 'Current', 6, 1800.00, 135.00, 0, 0, 'Due'),
 (10, 'HB-2627-00013', '2026-2027', 4, 'LIGHTING',    'Current', 3,  900.00,  67.50, 0, 0, 'Due');

commit;

-- ---------- Checks ----------
-- Top grid: each tax by quarter, plus arrears (the "2023-2026" column)
select xtaxtype,
       sum(xamount) filter (where xlinetype = 'Arrear')                    as arrear,
       sum(xamount) filter (where xlinetype = 'Current' and xquarter = 1) as q1,
       sum(xamount) filter (where xlinetype = 'Current' and xquarter = 2) as q2,
       sum(xamount) filter (where xlinetype = 'Current' and xquarter = 3) as q3,
       sum(xamount) filter (where xlinetype = 'Current' and xquarter = 4) as q4,
       sum(xamount) filter (where xlinetype = 'Current')                   as total
from holding_bill_detail
where zid = 10 and xbillno = 'HB-2627-00012'
group by rollup (xtaxtype)
order by xtaxtype nulls last;

-- Bottom grid: pay options (0 = arrears only, 1..4 = up to that quarter)
select u.upto as pay_upto_quarter,
       coalesce(sum(d.xamount) filter (where d.xlinetype = 'Current' and d.xquarter <= u.upto), 0) as present_bill,
       coalesce(sum(d.xrebate) filter (where d.xlinetype = 'Current' and d.xquarter <= u.upto), 0) as rebate,
       coalesce(sum(d.xamount)    filter (where d.xlinetype = 'Arrear'), 0)                        as due,
       coalesce(sum(d.xsurcharge) filter (where d.xlinetype = 'Arrear'), 0)                        as surcharge,
       coalesce(sum(d.xamount - d.xrebate) filter (where d.xlinetype = 'Current' and d.xquarter <= u.upto), 0)
     + coalesce(sum(d.xamount + d.xsurcharge) filter (where d.xlinetype = 'Arrear'), 0)             as total_with_due
from generate_series(0, 4) as u(upto)
cross join holding_bill_detail d
where d.zid = 10 and d.xbillno = 'HB-2627-00012'
group by u.upto
order by u.upto;
