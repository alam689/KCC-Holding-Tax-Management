# Bangladesh Administrative Boundary Data (Polygons)

How to get polygon boundaries for Bangladesh, from division and district down to thana/upazila and ward/union, and load them into PostgreSQL/PostGIS.

All the sources below use **WGS 84 (EPSG:4326)**: longitude/latitude in degrees, the same system as GPS. Your existing ward data in `imis_khulna.gis_wardpl` uses it too.

---

## Administrative levels

| Level | Unit | Count |
|---|---|---|
| ADM0 | Country | 1 |
| ADM1 | Division | 8 |
| ADM2 | District (zila) | 64 |
| ADM3 | Upazila / Thana | about 495 |
| ADM4 | Union, and in towns, ward | about 4,500 |

---

## Where to get the data

### 1. HDX, the UN's Humanitarian Data Exchange (start here)
- URL: https://data.humdata.org/dataset/cod-ab-bgd
- Search for "Bangladesh – Subnational Administrative Boundaries".
- Based on Bangladesh Bureau of Statistics (BBS) data, with all levels 0–4 including unions.
- Formats: Shapefile, GeoJSON, Geodatabase.
- Includes English names and official BBS codes (geo-codes).
- Free to use, including for government work.

### 2. geoBoundaries
- URL: https://www.geoboundaries.org
- Pick Bangladesh, then **ADM3** for upazila/thana or **ADM4** for union/ward.
- Formats: GeoJSON, Shapefile.
- Open licence; the shapes are simplified for faster maps.

### 3. GADM
- URL: https://gadm.org
- Bangladesh down to level 4 (union). Clean and consistent.
- **Licence:** free for non-commercial use only. Check before using it in a commercial product.

### 4. OpenStreetMap
- Access through Overpass Turbo (https://overpass-turbo.eu), osm-boundaries.com, or Geofabrik extracts (https://download.geofabrik.de/asia/bangladesh.html).
- Often has newer city and ward boundaries, but quality and completeness vary by area.

### 5. Official sources (most accurate for city wards)
- **BBS GIS Unit**: census maps on request.
- **LGED** (Local Government Engineering Department): upazila and union maps.
- **KCC (Khulna City Corporation)**, through the IMIS or Planning department. This is most likely where `gis_wardpl` came from.

> **City corporation wards:** the national datasets (HDX, GADM, geoBoundaries) may not show the latest KCC ward lines. For city wards, prefer KCC's own data (already in `imis_khulna`). Use the national datasets for thana, upazila and union.

---

## Loading the data into PostGIS

### Prerequisite: PostGIS enabled in the database
```sql
create extension if not exists postgis;
select postgis_full_version();
```

### Import with ogr2ogr (GDAL)
`ogr2ogr` comes with QGIS on Windows. On Ubuntu or Debian, install it with `apt install gdal-bin`.

```bash
ogr2ogr -f PostgreSQL "PG:host=localhost dbname=htms user=postgres" \
  bgd_admbnda_adm3.shp \
  -nln gis_upazila \
  -nlt PROMOTE_TO_MULTI \
  -t_srs EPSG:4326 \
  -lco GEOMETRY_NAME=geom
```

| Option | Meaning |
|---|---|
| `bgd_admbnda_adm3.shp` | Placeholder: use the filename from your download |
| `-nln gis_upazila` | Name of the new table |
| `-nlt PROMOTE_TO_MULTI` | Store every shape as a MultiPolygon |
| `-t_srs EPSG:4326` | Convert to WGS 84 if the file uses another system |
| `-lco GEOMETRY_NAME=geom` | Name of the geometry column |

PowerShell on Windows uses a backtick (`` ` ``) instead of `\` to continue a line, or put the command on one line.

### Alternative: QGIS (free desktop GIS)
1. Open the Shapefile or GeoJSON in QGIS and check the shapes on the map.
2. Use **Database → DB Manager → Import Layer/File** to save it into PostGIS.

---

## Useful queries

```sql
-- See one boundary as text (WKT), like a MULTIPOLYGON (((lon lat, ...))) string
-- adm3_en is the English-name column in the HDX files; other sources name it differently
select ST_AsText(geom) from gis_upazila where adm3_en = 'Daulatpur';

-- Area in km² and perimeter in km (::geography gives metres instead of degrees)
select adm3_en,
       round((ST_Area(geom::geography) / 1e6)::numeric, 3)        as area_km2,
       round((ST_Perimeter(geom::geography) / 1000)::numeric, 2)  as perimeter_km
from gis_upazila;

-- Which upazila contains a GPS point (longitude first, then latitude)
select adm3_en from gis_upazila
where ST_Contains(geom, ST_SetSRID(ST_MakePoint(89.505, 22.890), 4326));

-- Add a spatial index for fast map queries
create index if not exists ix_gis_upazila_geom on gis_upazila using gist (geom);
```

---

## Quick notes

- **WKT** (Well-Known Text) is the `MULTIPOLYGON (((lon lat, lon lat, ...)))` text format. Each pair is **longitude first, then latitude**.
- **EPSG:4326** is WGS 84, the GPS system. Don't confuse it with **4236**, a Taiwanese system.
- **Bangladesh's metre grid** is **EPSG:3106** (Gulshan 303 / Bangladesh Transverse Mercator), used for survey maps.
- **Plain `length(geom)` fails.** Use `ST_Length` for lines, and `ST_Perimeter` and `ST_Area` for polygons, with `::geography` to get metres.
- **`round(value, n)` needs a numeric value**, so cast first: `round((ST_Area(geom::geography))::numeric, 2)`.

