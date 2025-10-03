# /index.html
<!DOCTYPE html>
<html lang="vi">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1" />
  <title>VN 3D Map – Provinces & Villages</title>
  <link href="https://unpkg.com/maplibre-gl@3.6.1/dist/maplibre-gl.css" rel="stylesheet" />
  <script src="https://unpkg.com/maplibre-gl@3.6.1/dist/maplibre-gl.js"></script>
  <script src="https://unpkg.com/@turf/turf@6.5.0/turf.min.js"></script>
  <style>
    :root { --panel:#fff; --bd:#e5e7eb; --muted:#6b7280; --ink:#111827; }
    * { box-sizing: border-box; }
    html,body { height:100%; margin:0; font-family:ui-sans-serif,system-ui,-apple-system,Segoe UI,Roboto,sans-serif; color:var(--ink); }
    #app { display:grid; grid-template-columns: 1fr 360px; height:100vh; }
    #map { position:relative; min-height:320px; }
    #sidebar { border-left:1px solid var(--bd); padding:16px; overflow:auto; background:#fafafa; display:flex; flex-direction:column; gap:12px; }
    .header { display:flex; align-items:center; justify-content:space-between; gap:8px; }
    .title { font-weight:700; font-size:18px; }
    .sub { color:var(--muted); font-size:12px; }
    .btn { border:1px solid var(--bd); background:white; padding:8px 12px; border-radius:10px; cursor:pointer; }
    .btn:hover{ background:#f3f4f6; }
    .panel { background:var(--panel); border:1px solid var(--bd); border-radius:12px; padding:12px; box-shadow:0 2px 10px rgba(0,0,0,.06); }
    ul { margin:6px 0 0; padding-left:18px; } li { margin:4px 0; }
    .legend{ display:flex; gap:8px; align-items:center; font-size:12px; color:#374151; }
    .swatch{ width:14px; height:14px; border-radius:3px; border:1px solid #cbd5e1; }
    .swatch.base{ background:#cbd5e1; } .swatch.sel{ background:#94a3b8; }
    .marker{ background:white; border:1px solid var(--bd); border-radius:8px; padding:4px 6px; font-size:12px; white-space:nowrap; box-shadow:0 1px 6px rgba(0,0,0,.12); }
    .note{ font-size:11px; color:var(--muted); }
    .foot{ margin-top:auto; font-size:12px; color:var(--muted); }
    body.embed #app{ grid-template-columns:1fr; } body.embed #sidebar{ display:none; }
    #overlay{ position:absolute; top:10px; left:10px; z-index:10; display:none; gap:8px; align-items:center;
      background:rgba(255,255,255,.9); border:1px solid var(--bd); border-radius:12px; padding:8px 10px; box-shadow:0 2px 10px rgba(0,0,0,.06); font-size:12px; }
    body.embed #overlay{ display:inline-flex; } #overlay .dot{ width:8px; height:8px; border-radius:50%; background:#94a3b8; }
  </style>
</head>
<body>
  <div id="app">
    <div id="map"><div id="overlay"><span class="dot"></span><span id="overlayText">Chọn 1 tỉnh…</span></div></div>
    <aside id="sidebar">
      <div class="header">
        <div>
          <div class="title">Villages hỗ trợ</div>
          <div class="sub">Click 1 tỉnh để zoom & xem danh sách</div>
        </div>
        <button id="resetBtn" class="btn" title="Về toàn quốc (phím R)">Reset</button>
      </div>
      <div class="panel legend">
        <span class="swatch base"></span> Tỉnh | <span class="swatch sel"></span> Tỉnh đang chọn
        <span style="margin-left:auto; font-size:12px;">Terrain 3D</span>
      </div>
      <div id="currentProvince" class="panel">
        <div><strong>Tỉnh:</strong> <span id="provinceName">—</span></div>
        <div class="note">Đọc <code>/data/vn_provinces.geojson</code> nếu có; nếu không sẽ dùng dữ liệu demo.</div>
      </div>
      <div id="villagePanel" class="panel">
        <strong>Villages:</strong>
        <ul id="villageList"><li>—</li></ul>
      </div>
      <div class="foot">Deep-link: <code>?embed=1#province=sonla</code></div>
    </aside>
  </div>
  <script>
    // Embed UI toggle
    const EMBED = new URLSearchParams(location.search).get('embed') === '1';
    if (EMBED) document.body.classList.add('embed');

    // Target provinces (codes + name variants)
    const TARGETS = [
      { code: 'dienbien', names: ['Điện Biên','Dien Bien'] },
      { code: 'laichau', names: ['Lai Châu','Lai Chau'] },
      { code: 'sonla', names: ['Sơn La','Son La'] },
      { code: 'phutho', names: ['Phú Thọ','Phu Tho'] },
    ];
    const VILLAGES_URL = 'data/vn_villages.json';
    const PROVINCES_URL = 'data/vn_provinces.geojson';

    // Fallback: demo polygons (đảm bảo mở file trực tiếp vẫn xem được)
    const FALLBACK_PROVINCES = {"type":"FeatureCollection","features":[
      {"type":"Feature","properties":{"name":"Điện Biên","code":"dienbien"},"geometry":{"type":"Polygon","coordinates":[[[102.2,22.5],[103.7,22.5],[103.7,21.2],[102.2,21.2],[102.2,22.5]]] }},
      {"type":"Feature","properties":{"name":"Lai Châu","code":"laichau"},"geometry":{"type":"Polygon","coordinates":[[[102.9,23.0],[103.9,23.0],[103.9,22.0],[102.9,22.0],[102.9,23.0]]] }},
      {"type":"Feature","properties":{"name":"Sơn La","code":"sonla"},"geometry":{"type":"Polygon","coordinates":[[[103.3,21.7],[105.3,21.7],[105.3,20.6],[103.3,20.6],[103.3,21.7]]] }},
      {"type":"Feature","properties":{"name":"Phú Thọ","code":"phutho"},"geometry":{"type":"Polygon","coordinates":[[[104.8,21.6],[105.5,21.6],[105.5,20.8],[104.8,20.8],[104.8,21.6]]] }}
    ]};

    // Fallback villages (nếu fetch JSON lỗi)
    const FALLBACK_VILLAGES = {
      "Điện Biên": ["Che Can Village","Kha Village","Ta Phin Village"],
      "Lai Châu": ["Lao Chai Village","Si Thau Chai Village"],
      "Sơn La": ["Dong Xuong Village","Phay Village","Luot Villge","Muong Chien Village","Na Tau Village","Doi Village","Na Sang Village","Vat Village","Muong An Village","Na Bai Village"],
      "Phú Thọ": ["Coi Village","Lap Village","Du Village","Ke Village","Sung Village","Da Bia Village","Mo Hem Village","Buoi Cai Village"]
    };

    // Utils
    const norm = s => (s||'').toString().normalize('NFD').replace(/\p{Diacritic}/gu,'').toLowerCase().replace(/\s+/g,' ').trim();
    const matchTarget = name => TARGETS.find(t => t.names.some(x => norm(x) === norm(name)));
    const overlayText = txt => document.getElementById('overlayText').textContent = txt || 'Chọn 1 tỉnh…';

    // Map init: OSM + Terrain DEM + Sky
    const map = new maplibregl.Map({
      container: 'map',
      style: {
        "version": 8,
        "sources": {
          "osm": { "type": "raster", "tiles": ["https://tile.openstreetmap.org/{z}/{x}/{y}.png"], "tileSize": 256, "attribution": "© OpenStreetMap" },
          "terrain-dem": { "type": "raster-dem", "url": "https://demotiles.maplibre.org/terrain-tiles/tiles.json", "tileSize": 256 }
        },
        "layers": [
          { "id": "osm", "type": "raster", "source": "osm" },
          { "id": "sky", "type": "sky", "paint": { "sky-type":"atmosphere","sky-atmosphere-sun-intensity":15 } }
        ]
      },
      center: [105.3, 16.8],
      zoom: 5,
      pitch: 60,
      bearing: -20,
      antialias: true
    });

    let VILLAGES = {}; // populated after load
    let selectedCode = null;
    let markers = [];

    map.on('load', async () => {
      map.setTerrain({ source: 'terrain-dem', exaggeration: 1.5 });

      const [prov, villages] = await Promise.all([
        loadProvincesSafe(PROVINCES_URL),
        loadVillagesSafe(VILLAGES_URL)
      ]);

      VILLAGES = villages;
      initLayers(prov);
      fitAllVN();

      const initCode = getProvinceFromHash();
      if (initCode) selectProvinceByCode(initCode);
    });

    async function loadProvincesSafe(url){
      try {
        const res = await fetch(url, { cache: 'no-store' });
        if (!res.ok) throw new Error('fetch provinces failed');
        const gj = await res.json();
        const feats = (gj.features||[])
          .map(f => {
            const p = f.properties||{};
            const n = p.name || p['name:vi'] || p.NAME_1 || p.NAME_VI || p.Tinh || p.ten_tinh || p.PROVINCE || p.province || '';
            const mt = matchTarget(n);
            if (!mt) return null;
            return { type:'Feature', properties:{ name: mt.names[0], code: mt.code }, geometry: f.geometry };
          }).filter(Boolean);
        if (!feats.length) throw new Error('no matched provinces');
        return { type:'FeatureCollection', features: feats };
      } catch (e) {
        console.warn('Using fallback provinces (local preview OK)', e);
        return FALLBACK_PROVINCES;
      }
    }

    async function loadVillagesSafe(url){
      try {
        const r = await fetch(url, { cache:'no-store' });
        if (!r.ok) throw new Error('fetch villages failed');
        const data = await r.json();
        return data && typeof data === 'object' ? data : FALLBACK_VILLAGES;
      } catch (e) {
        console.warn('Using fallback villages (local preview OK)', e);
        return FALLBACK_VILLAGES;
      }
    }

    function initLayers(geojson){
      map.addSource('vn-provinces', { type:'geojson', data: geojson });

      map.addLayer({ id:'provinces-3d', type:'fill-extrusion', source:'vn-provinces',
        paint:{ 'fill-extrusion-color':'#cbd5e1','fill-extrusion-height':2500,'fill-extrusion-opacity':0.7 } });

      map.addLayer({ id:'provinces-selected-3d', type:'fill-extrusion', source:'vn-provinces',
        filter:['==',['get','code'],'' ],
        paint:{ 'fill-extrusion-color':'#94a3b8','fill-extrusion-height':12000,'fill-extrusion-opacity':0.95 } });

      map.addLayer({ id:'provinces-outline', type:'line', source:'vn-provinces',
        paint:{ 'line-color':'#334155','line-width':1.2 } });

      map.addLayer({ id:'provinces-hit', type:'fill', source:'vn-provinces', paint:{ 'fill-opacity':0 } });

      map.on('mousemove','provinces-hit', e => { map.getCanvas().style.cursor = (e.features?.length) ? 'pointer' : ''; });
      map.on('click','provinces-hit', e => {
        const f = e.features && e.features[0]; if (!f) return;
        const { name, code } = f.properties;
        applySelection(f, name, code);
        setHash(code);
      });

      document.getElementById('resetBtn').addEventListener('click', resetView);
      window.addEventListener('hashchange', () => { const code = getProvinceFromHash(); if (code) selectProvinceByCode(code); });
      window.addEventListener('keydown', e => { if (e.key.toLowerCase()==='r') resetView(); });
    }

    function applySelection(feature, name, code){
      selectedCode = code || null;
      map.setFilter('provinces-selected-3d', ['==',['get','code'], selectedCode || '' ]);
      fitToFeature(feature);
      renderVillageList(name);
      placeVillageMarkers(feature, name);
      document.getElementById('provinceName').textContent = name;
      overlayText(name);
      notifySelection(name, (VILLAGES[name]||[]).map(v => `${v}, ${name}`));
    }

    function renderVillageList(provinceName){
      const ul = document.getElementById('villageList'); ul.innerHTML = '';
      if (!provinceName) { ul.innerHTML = '<li>—</li>'; return; }
      const items = VILLAGES[provinceName] || [];
      if (!items.length) { ul.innerHTML = '<li>Không có dữ liệu</li>'; return; }
      for (const v of items) { const li = document.createElement('li'); li.textContent = `${v}, ${provinceName}`; ul.appendChild(li); }
    }

    function placeVillageMarkers(feature, provinceName){
      clearMarkers();
      const list = VILLAGES[provinceName] || []; if (!list.length) return;
      const center = turf.centerOfMass(feature).geometry.coordinates;
      const count = list.length;
      const radiusDeg = 0.18; // vì không có toạ độ thật
      const latFactor = Math.cos(center[1] * Math.PI / 180);
      list.forEach((name, i) => {
        const angle = (i / count) * Math.PI * 2;
        const dx = Math.cos(angle) * radiusDeg * latFactor;
        const dy = Math.sin(angle) * radiusDeg;
        const coord = [center[0] + dx, center[1] + dy];
        const el = document.createElement('div'); el.className = 'marker'; el.textContent = `${name}, ${provinceName}`;
        const m = new maplibregl.Marker({ element: el, anchor: 'bottom' }).setLngLat(coord).addTo(map);
        markers.push(m);
      });
    }
    function clearMarkers(){ for(const m of markers) m.remove(); markers = []; }

    function fitToFeature(feature){
      const bbox = turf.bbox(feature);
      map.fitBounds(bbox, { padding: EMBED ? 24 : 100, duration: 1400, pitch: 60, bearing: -20 });
    }
    function fitAllVN(){
      const src = map.getSource('vn-provinces'); if (!src) return;
      const data = src._data || src._options?.data || FALLBACK_PROVINCES; // vì MapLibre không expose public getter
      const bbox = turf.bbox(data);
      map.fitBounds(bbox, { padding: EMBED ? 16 : 60, duration: 1000, pitch: 60, bearing: -20 });
      overlayText('Chọn 1 tỉnh…');
    }
    function resetView(){
      selectedCode = null;
      map.setFilter('provinces-selected-3d', ['==',['get','code'],'' ]);
      clearMarkers();
      document.getElementById('provinceName').textContent = '—';
      renderVillageList(null);
      fitAllVN();
      setHash('');
      notifySelection(null, []);
    }

    // Deep-link
    function setHash(code){
      const base = location.href.split('#')[0];
      if (!code) { history.replaceState(null,'',base); return; }
      history.replaceState(null,'',`${base}#province=${encodeURIComponent(code)}`);
    }
    function getProvinceFromHash(){
      const params = new URLSearchParams((location.hash||'').replace(/^#/,'?'));
      return params.get('province');
    }
    function selectProvinceByCode(code){
      const src = map.getSource('vn-provinces');
      const data = (src && (src._data || src._options?.data)) || FALLBACK_PROVINCES;
      const f = data.features.find(ft => (ft.properties||{}).code === code);
      if (!f) return;
      applySelection(f, f.properties.name, f.properties.code);
    }

    // Bridge → Framer
    function notifySelection(name, villages){
      try { window.parent && window.parent !== window && window.parent.postMessage({ type:'vn-map-select', province:name, villages }, '*'); } catch {}
    }
  </script>
</body>
</html>

# /data/vn_provinces.geojson
{
  "type": "FeatureCollection",
  "features": [
    { "type":"Feature","properties":{"name":"Điện Biên","code":"dienbien"},
      "geometry":{"type":"Polygon","coordinates":[[[102.2,22.5],[103.7,22.5],[103.7,21.2],[102.2,21.2],[102.2,22.5]]] } },
    { "type":"Feature","properties":{"name":"Lai Châu","code":"laichau"},
      "geometry":{"type":"Polygon","coordinates":[[[102.9,23.0],[103.9,23.0],[103.9,22.0],[102.9,22.0],[102.9,23.0]]] } },
    { "type":"Feature","properties":{"name":"Sơn La","code":"sonla"},
      "geometry":{"type":"Polygon","coordinates":[[[103.3,21.7],[105.3,21.7],[105.3,20.6],[103.3,20.6],[103.3,21.7]]] } },
    { "type":"Feature","properties":{"name":"Phú Thọ","code":"phutho"},
      "geometry":{"type":"Polygon","coordinates":[[[104.8,21.6],[105.5,21.6],[105.5,20.8],[104.8,20.8],[104.8,21.6]]] } }
  ]
}

# /data/vn_villages.json
{
  "Điện Biên": ["Che Can Village","Kha Village","Ta Phin Village"],
  "Lai Châu": ["Lao Chai Village","Si Thau Chai Village"],
  "Sơn La": ["Dong Xuong Village","Phay Village","Luot Villge","Muong Chien Village","Na Tau Village","Doi Village","Na Sang Village","Vat Village","Muong An Village","Na Bai Village"],
  "Phú Thọ": ["Coi Village","Lap Village","Du Village","Ke Village","Sung Village","Da Bia Village","Mo Hem Village","Buoi Cai Village"]
}

# /.github/workflows/pages.yml
name: Deploy to GitHub Pages
on:
  push:
    branches: [ "main" ]
  workflow_dispatch:
permissions:
  contents: read
  pages: write
  id-token: write
concurrency:
  group: "pages"
  cancel-in-progress: true
jobs:
  deploy:
    environment:
      name: github-pages
      url: ${{ steps.deployment.outputs.page_url }}
    runs-on: ubuntu-latest
    steps:
      - name: Checkout
        uses: actions/checkout@v4
      - name: Setup Pages
        uses: actions/configure-pages@v5
      - name: Upload artifact
        uses: actions/upload-pages-artifact@v3
        with:
          path: '.'
      - name: Deploy to GitHub Pages
        id: deployment
        uses: actions/deploy-pages@v4

# /framer/MapReceiver.tsx
import * as React from "react";
import { addPropertyControls, ControlType } from "framer";

export default function MapReceiver(props: { listen: string }) {
  const { listen } = props;
  const [province, setProvince] = React.useState<string | null>(null);
  const [villages, setVillages] = React.useState<string[]>([]);

  React.useEffect(() => {
    const onMsg = (e: MessageEvent) => {
      const d = e?.data;
      if (!d || d.type !== "vn-map-select") return;
      // Vì cross-origin, không kiểm tra origin ở demo; sản xuất nên whitelist.
      setProvince(d.province || null);
      setVillages(Array.isArray(d.villages) ? d.villages : []);
    };
    window.addEventListener("message", onMsg);
    return () => window.removeEventListener("message", onMsg);
  }, [listen]);

  return (
    <div style={{ padding: 12, fontFamily: "ui-sans-serif, system-ui" }}>
      <div style={{ fontWeight: 700, marginBottom: 8 }}>VN Map Selection</div>
      <div style={{ fontSize: 12, color: "#6b7280", marginBottom: 8 }}>
        Nhúng bản đồ qua Embed. Tự động nhận sự kiện chọn tỉnh.
      </div>
      <div style={{ marginBottom: 8 }}>
        <strong>Tỉnh:</strong> {province || "—"}
      </div>
      <div>
        <strong>Villages:</strong>
        <ul style={{ margin: "6px 0 0", paddingLeft: 18 }}>
          {villages.length ? villages.map((v, i) => <li key={i}>{v}</li>) : <li>—</li>}
        </ul>
      </div>
    </div>
  );
}

addPropertyControls(MapReceiver, {
  listen: { type: ControlType.String, title: "Listen", defaultValue: "*" },
});

# /README.md
# VN 3D Map – Provinces & Villages

## Run
- **Tải về & mở trực tiếp** `index.html` vẫn chạy (fallback inline).  
- Hoặc bật server tĩnh (khuyến nghị): `python3 -m http.server` rồi mở `http://localhost:8000`.

## Deploy (GitHub Pages)
1. Tạo repo, push toàn bộ files.  
2. Settings → Pages → Build and deployment = **GitHub Actions**.  
3. Mỗi lần push → auto deploy (workflow đã kèm).  
4. URL Pages hiển thị trong tab Actions (job “Deploy to GitHub Pages”).

## Embed vào Framer
- Thêm **Embed**: `src = https://<user>.github.io/<repo>/?embed=1`  
- Auto select: thêm `#province=<code>` (`dienbien|laichau|sonla|phutho`)  
  - Ví dụ: `...?embed=1#province=sonla`  
- Nhận sự kiện trong Framer Code:
```ts
window.addEventListener("message", (e) => {
  if (e.data?.type === "vn-map-select") {
    console.log(e.data.province, e.data.villages);
  }
});
