--- Holdings
select * from gis_buildings --bin build_holdings
select * from holding_types --holding_type
select * from property_type --proptypeid
select * from property_use  --propuseid
select * from tax_payer_type  --taxpayertypeid
select * from gis_taxzone  --taxzoneid
select * from road_names  --road_name_id
select * from  gis_wardpl --ward
----gis_buildings
select * from gis_wardpl order by ward --ward
select * from gis_roadline--roadcd
select * from bldguses--bldguse
select * from usecatgs--usecatg

select tenancy,bankno,address,area_sqf,aux_build, householdnum,hhmembers,holdingext from build_holdings

select * from build_holdings where taxcd in (select taxcd from build_holdings_fsm)

select * from gis_wardpl
select id,bin,roadcd from build_road---May Be not required
select roadcd,geom,roadnam,rdlen,rdwidth,rdcarwdth,gis_roadline from gis_roadline where roadnam is not null order by roadnam
select ward,road_code,road_name,id,created_at,updated_at,road_names from road_names
select bin,ward,roadcd,roadname,structype,flrcount,bldgarea,bldguse,geom,taxstatus,wtrsppl_pmtsts,survey_road_id,btype from gis_buildings where ward in (select ward from gis_wardpl )
select ward,taxzoneid,holding_number,holdingext,taxcd,road_name_id,(select road_code from road_names where id=build_holdings.road_name_id),
       ownername,contact,address,id,
       (select geom from gis_roadline where roadcd=(select roadcd from gis_buildings where bin=build_holdings.bin)) from build_holdings order by road_name_id


select roadcd,geom,roadnam,rdlen,rdwidth,rdcarwdth,gis_roadline from gis_roadline where roadcd in (select roadcd from gis_buildings)

