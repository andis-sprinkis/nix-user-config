// ==UserScript==
// @name        ss.com, ss.lv maps links
// @namespace   https://sprinkis.com
// @match       https://www.ss.com/*
// @match       https://www.ss.lv/*
// @grant       GM_registerMenuCommand
// @grant       GM_openInTab
// @grant       GM_setClipboard
// @run-at      document-end
// @version     0.9.2
// @author      Andis Spriņķis
// @description Display the location services links of Google Maps, Apple Maps, OpenStreetMap, BalticMaps, LĢIA Kartes and the geo URI in the ss.com, ss.lv listings, plus Violentmonkey menu commands.
// @downloadURL https://raw.githubusercontent.com/andis-sprinkis/nix-user-config/refs/heads/master/.local/share/userscripts/sscom_sslv_gmaps_link.user.js
// @updateURL   https://raw.githubusercontent.com/andis-sprinkis/nix-user-config/refs/heads/master/.local/share/userscripts/sscom_sslv_gmaps_link.user.js
// ==/UserScript==

(() => {
  // Set to false if you only want the Violentmonkey right-click/extension menu commands
  const SHOW_INLINE_LINKS = true;

  // Separator used when copying coordinates to clipboard ("\t" for spreadsheets/GIS, " " for space-separated)
  const CLIPBOARD_SEPARATOR = "\t";

  const mapLinkElement = document.getElementById("mnu_map");

  if (!mapLinkElement?.parentElement) return;

  const onClickAttr = mapLinkElement.getAttribute("onclick");

  if (!onClickAttr) {
    console.error("The map link element 'onclick' attribute to match the coordinates from is not found.");
    return;
  }

  const latLonMatch = onClickAttr.match(/c=(-?\d+\.\d+),\s?(-?\d+\.\d+),\s?\d+'\)/);

  if (latLonMatch?.length !== 3) {
    console.error("No latitude and longitude match within the map link element 'onclick' attribute.");
    return;
  }

  const lat = Number.parseFloat(latLonMatch[1]);
  const lon = Number.parseFloat(latLonMatch[2]);

  if (!Number.isFinite(lat) || !Number.isFinite(lon)) {
    console.error("Invalid latitude or longitude values extracted.");
    return;
  }

  // Convert WGS84 (lat, lon) to LKS-92 / Latvia TM (x, y) for LĢIA Kartes
  // Note: LĢIA Kartes uses X = Northing and Y = Easting
  const wgs84ToLks92 = (latDeg, lonDeg) => {
    const a = 6378137.0;
    const f = 1 / 298.257222101;
    const e2 = 2 * f - f * f;
    const ep2 = e2 / (1 - e2);

    const k0 = 0.9996;
    const lon0 = (24 * Math.PI) / 180;
    const falseEasting = 500000.0;
    const falseNorthing = -6000000.0;

    const phi = (latDeg * Math.PI) / 180;
    const lam = (lonDeg * Math.PI) / 180;

    const sinPhi = Math.sin(phi);
    const cosPhi = Math.cos(phi);
    const tanPhi = Math.tan(phi);

    const N = a / Math.sqrt(1 - e2 * sinPhi * sinPhi);
    const T = tanPhi * tanPhi;
    const C = ep2 * cosPhi * cosPhi;
    const A = cosPhi * (lam - lon0);

    const M =
      a *
      ((1 - e2 / 4 - (3 * e2 * e2) / 64 - (5 * e2 * e2 * e2) / 256) * phi -
        ((3 * e2) / 8 + (3 * e2 * e2) / 32 + (45 * e2 * e2 * e2) / 1024) * Math.sin(2 * phi) +
        ((15 * e2 * e2) / 256 + (45 * e2 * e2 * e2) / 1024) * Math.sin(4 * phi) -
        ((35 * e2 * e2 * e2) / 3072) * Math.sin(6 * phi));

    const easting =
      falseEasting +
      k0 *
        N *
        (A +
          ((1 - T + C) * Math.pow(A, 3)) / 6 +
          ((5 - 18 * T + T * T + 72 * C - 58 * ep2) * Math.pow(A, 5)) / 120);

    const northing =
      falseNorthing +
      k0 *
        (M +
          N *
            tanPhi *
            ((A * A) / 2 +
              ((5 - T + 9 * C + 4 * C * C) * Math.pow(A, 4)) / 24 +
              ((61 - 58 * T + T * T + 600 * C - 330 * ep2) * Math.pow(A, 6)) / 720));

    return {
      x: northing.toFixed(2),
      y: easting.toFixed(2),
    };
  };

  const { x: lksX, y: lksY } = wgs84ToLks92(lat, lon);

  // Construct URLs safely using the native URL and URLSearchParams APIs
  const urlGoogleMaps = new URL("https://www.google.com/maps");
  urlGoogleMaps.searchParams.set("t", "k");
  urlGoogleMaps.searchParams.set("q", `loc:${lat}+${lon}`);
  // Does not insert the map pinpoint: `https://www.google.com/maps/search/?api=1&query=${lat},${lon}`

  const urlAppleMaps = new URL("https://maps.apple.com/place");
  urlAppleMaps.searchParams.set("coordinate", `${lat},${lon}`);

  const urlOpenStreetMap = new URL("https://www.openstreetmap.org/search");
  urlOpenStreetMap.searchParams.set("query", `${lat}, ${lon}`);

  // "Karšu slāņi"
  // - "Ortofoto karte", "ar nosaukumiem"
  // - "Interešu punkti" (all)
  // - "Kadastra informācija"
  // - "Administratīvais iedalījums" (all)
  // Right click, "Norādes uz" ("Maršruta izveide")
  const urlBalticMaps = new URL(
    `https://balticmaps.eu/lv/c___${lat}-${lon}-18/w___driving-${lat},${lon}/bl___pl/nosaukumi/kadastrs/admin_ied/q___`
  );

  // LĢIA Kartes (LKS-92 / Latvia TM coordinates: X = Northing, Y = Easting)
  const urlLgia = new URL("https://kartes.lgia.gov.lv/");
  urlLgia.searchParams.set("x", lksX);
  urlLgia.searchParams.set("y", lksY);
  urlLgia.searchParams.set("zoom", "9");
  urlLgia.searchParams.set("basemap", "hibridkarte");

  const uriGeo = `geo:${lat},${lon}`;

  console.info(
    `Latitude, longitude:
${lat}, ${lon}

LKS-92 (X, Y):
${lksX}, ${lksY}

Google Maps:
${urlGoogleMaps.href}

OpenStreetMap:
${urlOpenStreetMap.href}

Apple Maps:
${urlAppleMaps.href}

BalticMaps:
${urlBalticMaps.href}

LĢIA Kartes:
${urlLgia.href}

geo URI:
${uriGeo}
`,
  );

  const mapLinks = [
    { label: "Google Maps", url: urlGoogleMaps.href, newTab: true },
    { label: "Apple Maps", url: urlAppleMaps.href, newTab: true },
    { label: "OpenStreetMap", url: urlOpenStreetMap.href, newTab: true },
    { label: "BalticMaps", url: urlBalticMaps.href, newTab: true },
    { label: "LĢIA Kartes", url: urlLgia.href, newTab: true },
    { label: "geo URI", url: uriGeo, newTab: false },
  ];

  const fragment = document.createDocumentFragment();

  for (const { label, url, newTab } of mapLinks) {
    if (SHOW_INLINE_LINKS) {
      const span = document.createElement("span");
      span.className = "td15";

      const anchor = document.createElement("a");
      anchor.href = url;
      anchor.className = "ads_opt_link_map";
      anchor.textContent = label;

      if (newTab) {
        anchor.target = "_blank";
        anchor.rel = "noreferrer noopener";
      }

      span.append(" [", anchor, "]");
      fragment.append(span);
    }

    GM_registerMenuCommand(`Open in ${label}`, () => {
      if (newTab) {
        GM_openInTab(url, { active: true });
      } else {
        window.location.href = url;
      }
    });
  }

  if (SHOW_INLINE_LINKS) {
    mapLinkElement.parentElement.after(fragment);
  }

  GM_registerMenuCommand(`Copy WGS84 (${lat}\t${lon})`, () => {
    GM_setClipboard(`${lat}${CLIPBOARD_SEPARATOR}${lon}`);
  });

  GM_registerMenuCommand(`Copy LKS-92 (${lksX}\t${lksY})`, () => {
    GM_setClipboard(`${lksX}${CLIPBOARD_SEPARATOR}${lksY}`);
  });
})();
