<%@ LANGUAGE="JSCRIPT" %>
<%
// skyevents.asp - Sky Events & Comets helper for the ACP web UI (put in Doc Root\ac)
// Site (location, time zone, DST, ACP minimum elevation) comes from ac\site.asp via SiteInfo().
//
//   ?mag=12&minalt=20[&date=YYYY-MM-DD][&refresh=1]
//                                   comets brighter than mag that rise above minalt in darkness on the night starting
//                                   on date (default tonight; refresh=1: ignore the COBS cache)
//   ?month=YYYY-MM&mag=12           events of that month (Moon phases, meteor showers, own list, comets)
//   ?chart=<des>[&date=][&hour=][&span=]  comet path (span hours from date at local hour; default PATH_DAYS
//                                   at the comet's best hour) and the chart size around it
//   ?sky=1&ra=&dec=&r=              Sky Chart named stars and constellation lines, NGC/IC deep sky (ngcic.txt) within r degrees
//   ?obs=<des>&back=60              COBS observations [date, mag, V/C]
//   ?status=1                       data files
//
// Marco Lorenzi - www.glitteringlights.com
// Revision History:
// 03-Nov-26 mlo 1.0.0 - Initial version
// 14-Nov-26 mlo 1.1.0 - Site from site.asp (SiteInfo); COBS: is-observed=true, User-Agent, download results
//                       shown instead of silently using an old cache, refresh=1; day details; comet path + stars
// 14-Nov-26 mlo 1.1.1 - COBS Planner API for tonight (constellation, motion, trend, magnitude basis);
//                       light curve skips "fainter than" upper limits (exclude_faint)
// 14-Nov-26 mlo 1.1.2 - skip lines not in the comet format (COBS lists some active asteroids, e.g. Phaethon,
//                       in the asteroid format) and any object whose position cannot be computed
// 14-Nov-26 mlo 1.2.0 - tonight's visible comets with altitude curves, Sun/Moon elongation, motion and PA;
//                       events per calendar month; star chart with the camera field of view (from ACP logs);
//                       day details and the old path map removed
// 14-Nov-26 mlo 1.3.0 - night chooser (date=); chart path date/hour/span adjustable (defaults optimised);
//                       sky=1 region query for pan/zoom (PinPoint catalogue stars come from pinstars.asp)
// 15-Nov-26 mlo 1.3.1 - downloaded COBS/MPC files kept in their own folder ac\cobs\; observation files of
//                       comets not looked at for OBS_KEEP_DAYS are deleted
// 15-Nov-26 mlo 1.4.0 - chart: default 10-day path, chart sized to the path; camera field removed
// 15-Nov-26 mlo 1.5.0 - chart: camera field data back (ACP log plate solve, else CAM_* settings) for the optional
//                       frame; nights other than tonight use ACP's comet database and no COBS values;
//                       comet rise/set times; visible = above minalt between sunset and sunrise (VIS_SUN);
//                       camera frame from the connected camera (pixels) and rotator (sky PA) when available
// 16-Nov-26 mlo 1.5.1 - other nights: COBS elements (magnitudes fitted to observations) as tonight, ACP's comet
//                       file only when COBS is not available (MPC magnitudes are often much too faint, which left
//                       the list empty); sched=1 lists Scheduler targets for the chart and the comet panel
// 20-Nov-26 mlo 1.5.6-1.5.8 - constellation computed from the comet's position (Roman 1987 boundaries) when COBS
//                       has none (other nights); deep sky from ac\ngcic.txt (NGC + IC, OpenNGC) instead of the
//                       Sky Chart deep.txt: [ra, dec, type, mag, major', minor', PA, id, Messier, common name];
//                       only=<key> returns that comet for the date whatever its magnitude/altitude (comet panel)
// 07-Dec-26 mlo 1.5.9 - each comet says whether it is in ACP's comet database (acp: true/false, null = no
//                       CometEls.txt) and, for comets that are also numbered minor planets (107P = 4015...),
//                       its ACP minor-planet target (mp: "MP 04015")

// ---------------- SETTINGS ----------------
var ELEMENTS   = "COBS"; // "COBS" = elements with H,K fitted to observations (best prediction), "ACP" or "MPC"
var ASCOM_DIR  = "C:\\Program Files (x86)\\Common Files\\ASCOM\\";
var COMET_FILE = ASCOM_DIR + "MPCCOMET\\CometEls.txt";   // for "ACP": written by UpdateMPCs.js / UpdateComets.js
var SCHED_DB   = "C:\\Program Files (x86)\\ACP Scheduler\\SchedulerData.mdb";   // read when Scheduler is not running
var MPC_URL    = "https://www.minorplanetcenter.net/iau/MPCORB/CometEls.txt";
var COBS_EL    = "https://cobs.si/api/elements.api?format=mpc&mag=obs&is-observed=true";
var COBS_LIST  = "https://cobs.si/api/comet_list.api?is-observed=true&cur-mag=18&page=1";
var COBS_OBS   = "https://cobs.si/api/obs_list.api?format=json&exclude_not_accurate=true&exclude_faint=true";
var COBS_PLAN  = "https://cobs.si/api/planner.api?sun_alt=-18&lim_mag=18&min_alt=0&min_sol=0&min_moon=0";
var EL_HOURS   = 24;     // elements cache life (hours)
var OBS_KEEP_DAYS = 30;  // COBS observation files of a comet not looked at for this long are deleted
var COBS_HOURS = 6;      // COBS magnitudes / observations cache life (hours)
var SUN_ALT    = -18;    // astronomical darkness (dark window, chart best hour)
var VIS_SUN    = -0.833; // a comet is "visible" if above minalt while the Sun is below this: sunset to sunrise
var STEP_MIN   = 15;     // altitude curve step (min)
var CURVE_BACK = 30;     // days of predicted magnitude before tonight (light curve)
var CURVE_FWD  = 30;     // days after tonight (trend sparkline and light curve)
var PATH_DAYS  = 10;            // default comet path shown on the chart (days)
// Camera frame (optional on the chart). Plate scale and position angle come from the newest ACP run log with a
// plate solve ("True binned plate scales" / "Imager sky position angle"); otherwise from these values.
var CAM_FL     = 276;           // focal length, mm
var CAM_PIX    = 3.76;          // pixel size, micron
var SENSOR_PX  = [9576, 6388];  // pixels X, Y (unbinned), here ZWO ASI6200MM
var CAMERA_PA  = 0;             // imager position angle, deg (N through E)
var LOG_DIRS   = [];            // ACP log folders; empty = ACP local user's log folder + web users' logs
var PATH_MAX_DAYS = 60;         // longest path shown
var SHOWERS = [ // name, month, day (peak dates shift +-1 day by year)
  ["Quadrantids",1,3],["Lyrids",4,22],["Eta Aquariids",5,6],["Southern Delta Aquariids",7,30],
  ["Perseids",8,12],["Draconids",10,8],["Orionids",10,21],["Leonids",11,17],["Geminids",12,14],["Ursids",12,22]];
// Comets that are also numbered minor planets ("dual status"): ACP knows them only in MPCORB, so the Scheduler
// target is "MP <number>" (5 digits, packed above 99999). Add others here if needed.
var DUAL = { "95P": 2060, "107P": 4015, "133P": 7968, "174P": 60558, "176P": 118401, "282P": 323137, "288P": 300163,
             "362P": 457175, "433P": 248370 };
var EXTRA_EVENTS = [ // YYYY-MM-DD, title - your own list (eclipses etc.), verify dates
  ["2027-02-06","Annular solar eclipse"],["2027-08-02","Total solar eclipse"]];
// ------------------------------------------

var D2R = Math.PI / 180, K = 0.01720209895, EPS = 23.4392911 * D2R;
var fso = new ActiveXObject("Scripting.FileSystemObject");
var ROOT = "C:\\Users\\Public\\Documents\\ACP Web Data\\Doc Root";
try { ROOT = String(Util.Prefs.WebRoot).replace(/\\$/, ""); } catch (e) {}
var AC_DIR = ROOT + "\\ac\\", SKY_DIR = AC_DIR + "SkyChart\\", CACHE_DIR = AC_DIR + "cobs\\";
var DEEP_FILE = AC_DIR + "ngcic.txt", DEEP_MAX = 600;   // NGC/IC deep sky (OpenNGC); at most DEEP_MAX objects per chart, brightest first
try { if (!fso.FolderExists(CACHE_DIR)) fso.CreateFolder(CACHE_DIR); } catch (e) {}

// ---- Site: SiteInfo() is loaded from ac\site.asp (single source; ac\site.txt = fallback) ----
function SiteCode() {
  var t = fso.OpenTextFile(AC_DIR + "site.asp", 1).ReadAll();
  var a = t.indexOf("function SiteInfo()"), m = /\r?\n\/\/[ \t]*-{20,}/g, b;
  if (a < 0) throw new Error("SiteInfo() not found");
  m.lastIndex = a; b = m.exec(t);
  if (!b) throw new Error("end marker of SiteInfo() not found");
  return t.substring(a, b.index);
}
var Site = null, SiteErr = "";
try { eval(SiteCode()); Site = SiteInfo(); } catch (e) { SiteErr = "site.asp: " + (e.message || String(e)); }
if (Site && (Site.lat == null || Site.lon == null)) SiteErr = "site location not available from ACP, telescope or ac\\site.txt";
if (SiteErr) { Response.ContentType = "application/json"; Response.Write('{"error":' + js(SiteErr) + '}'); Response.End(); }
var LAT = Site.lat, LON = Site.lon;
function offH(jd) { return Site.offsetAt((jd - 2440587.5) * 864e5); }   // UTC offset (h) at that moment, DST included

function q(n, d) { var v = String(Request.QueryString(n)); var f = parseFloat(v); return isNaN(f) ? d : f; }
function qs(n) { var v = String(Request.QueryString(n)); return v == "undefined" ? "" : v; }
var MAG = q("mag", 12), REFRESH = qs("refresh") == "1", ONLY = qs("only");   // only=<key>: that comet, whatever its magnitude and altitude
var MINALT = q("minalt", Site.minElev != null ? Site.minElev : 25);

// ---- Files and downloads (each download result is reported in "sources") ----
var SRC = [];
function readText(p) { try { var f = fso.OpenTextFile(p, 1); var t = f.ReadAll(); f.Close(); return t; } catch (e) { return null; } }
function writeText(p, t) { try { var f = fso.CreateTextFile(p, true); f.Write(t); f.Close(); } catch (e) {} }
function ageH(p) { return (new Date() - new Date(fso.GetFile(p).DateLastModified)) / 3.6e6; }
function http(url) {
  var r = { text: null, status: 0, error: "" };
  try {
    var x = new ActiveXObject("MSXML2.ServerXMLHTTP.6.0");
    x.setTimeouts(5000, 5000, 15000, 30000);
    x.open("GET", url, false);
    x.setRequestHeader("User-Agent", "ACP-SkyEvents/1.1 (ACP Observatory Control web add-on)");
    x.send();
    r.status = x.status;
    if (x.status == 200 && x.responseText.length > 20) r.text = x.responseText; else r.error = "HTTP " + x.status + " " + x.statusText;
  } catch (e) { r.error = e.description || e.message || String(e); }
  return r;
}
function cached(name, url, file, maxH, force) {
  var s = { name: name, url: url, state: "", error: "", date: null }, t = null, has = fso.FileExists(file);
  if (has && !force && ageH(file) < maxH) { t = readText(file); s.state = "cache"; }
  else {
    var r = http(url);
    if (r.text) { writeText(file, r.text); t = r.text; s.state = "downloaded"; }
    else { s.error = r.error; if (has) { t = readText(file); s.state = "old copy (download failed)"; } else s.state = "failed"; }
  }
  if (fso.FileExists(file)) s.date = new Date(fso.GetFile(file).DateLastModified).getTime();
  SRC.push(s);
  return t;
}

// ---- Maths ----
function sinh(x) { return (Math.exp(x) - Math.exp(-x)) / 2; }
function cosh(x) { return (Math.exp(x) + Math.exp(-x)) / 2; }
function log10(x) { return Math.log(x) / Math.LN10; }
function p2(n) { return (n < 10 ? "0" : "") + n; }
function jdCal(y, m, d) {
  if (m <= 2) { y--; m += 12; } var A = Math.floor(y / 100), B = 2 - A + Math.floor(A / 4);
  return Math.floor(365.25 * (y + 4716)) + Math.floor(30.6001 * (m + 1)) + d + B - 1524.5;
}
function fmt(jd) {   // local date/time "YYYY-MM-DD hh:mm"
  var d = new Date(Math.round((jd - 2440587.5) * 1440 + offH(jd) * 60) * 60000);
  return d.getUTCFullYear() + "-" + p2(d.getUTCMonth() + 1) + "-" + p2(d.getUTCDate()) + " " + p2(d.getUTCHours()) + ":" + p2(d.getUTCMinutes());
}
function localMidnight(y, m, d) { var j = jdCal(y, m, d); return j - offH(j) / 24; }
function parseDate(s, def) { return /^\d{4}-\d{2}-\d{2}$/.test(s) ? [+s.substr(0, 4), +s.substr(5, 2), +s.substr(8, 2)] : def; }
function key(s) {   // "12P/Pons-Brooks" -> "12P", "C/2023 A3 (Name)" -> "C/2023 A3"
  var m = /^\s*(\d+[PDI])/.exec(s); if (m) return m[1];
  return s.replace(/\s*\(.*$/, "").replace(/\s+/g, " ").replace(/^\s+|\s+$/g, "");
}

// Sun and Moon, low precision (Sun ~0.01 deg, Moon ~0.1 deg), J2000 equinox
function sunGeo(jd) {
  var T = (jd - 2451545) / 36525, M = (357.52911 + 35999.05029 * T) * D2R;
  var C = (1.914602 - 0.004817 * T) * Math.sin(M) + 0.019993 * Math.sin(2 * M) + 0.000289 * Math.sin(3 * M);
  var e = 0.016708634 - 0.000042037 * T;
  return { lon: (280.46646 + 36000.76983 * T + C - 1.397 * T) * D2R, R: 1.000001018 * (1 - e * e) / (1 + e * Math.cos(M + C * D2R)) };
}
function moonArgs(jd) {
  var T = (jd - 2451545) / 36525;
  return { T: T, D: (297.8501921 + 445267.1114034 * T) * D2R, M: (357.5291092 + 35999.0502909 * T) * D2R,
           Mp: (134.9633964 + 477198.8675055 * T) * D2R, F: (93.2720950 + 483202.0175233 * T) * D2R };
}
function moonLon(jd) {
  var a = moonArgs(jd);
  return (218.3164477 + 481267.88123421 * a.T + 6.289 * Math.sin(a.Mp) + 1.274 * Math.sin(2 * a.D - a.Mp) + 0.658 * Math.sin(2 * a.D)
        + 0.214 * Math.sin(2 * a.Mp) - 0.186 * Math.sin(a.M) - 0.114 * Math.sin(2 * a.F) - 1.397 * a.T) * D2R;
}
function moonLat(jd) {
  var a = moonArgs(jd);
  return (5.128 * Math.sin(a.F) + 0.2806 * Math.sin(a.Mp + a.F) + 0.2777 * Math.sin(a.Mp - a.F) + 0.1732 * Math.sin(2 * a.D - a.F)) * D2R;
}
function ecl2eq(l, b) {
  return { ra: Math.atan2(Math.sin(l) * Math.cos(EPS) - Math.tan(b) * Math.sin(EPS), Math.cos(l)),
           dec: Math.asin(Math.sin(b) * Math.cos(EPS) + Math.cos(b) * Math.sin(EPS) * Math.sin(l)) };
}
function moonElong(jd) { var x = (moonLon(jd) - sunGeo(jd).lon) / D2R; return ((x % 360) + 360) % 360; }
function altOf(ra, dec, jd) {
  var H = (280.46061837 + 360.98564736629 * (jd - 2451545) + LON) * D2R - ra, la = LAT * D2R;
  return Math.asin(Math.sin(la) * Math.sin(dec) + Math.cos(la) * Math.cos(dec) * Math.cos(H)) / D2R;
}
function sunAlt(jd) { var p = ecl2eq(sunGeo(jd).lon, 0); return altOf(p.ra, p.dec, jd); }
function moonAlt(jd) { var p = ecl2eq(moonLon(jd), moonLat(jd)); return altOf(p.ra, p.dec, jd); }
function crossings(f, h0, jd0, hours) {   // times when f(jd) crosses h0: [{jd, up}]
  var out = [], step = 10 / 1440, a = jd0, fa = f(a) - h0;
  for (var t = jd0 + step; t <= jd0 + hours / 24 + 1e-9; t += step) {
    var fb = f(t) - h0;
    if ((fa < 0) != (fb < 0)) {
      var lo = t - step, hi = t;
      for (var i = 0; i < 20; i++) { var m = (lo + hi) / 2; if ((f(m) - h0 < 0) == (fa < 0)) lo = m; else hi = m; }
      out.push({ jd: (lo + hi) / 2, up: fa < 0 });
    }
    fa = fb;
  }
  return out;
}

// ---- Constellation of a J2000 position: Roman (1987, CDS VI/42) table, B1875 boundaries: RA from, RA to (h), Dec from (deg)
var CON_TAB = "0,24,88,UMi;8,14.5,86.5,UMi;21,23,86.1667,UMi;18,21,86,UMi;0,8,85,Cep;9.1667,10.6667,82,Cam;0,5,80,Cep;10.6667" +
  ",14.5,80,Cam;17.5,18,80,UMi;20.1667,21,80,Dra;0,3.5083,77,Cep;11.5,13.5833,77,Cam;16.5333,17.5,75,UMi;20.1667," +
  "20.6667,75,Cep;7.9667,9.1667,73.5,Cam;9.1667,11.3333,73.5,Dra;13,16.5333,70,UMi;3.1,3.4167,68,Cas;20.4167,20.6" +
  "667,67,Dra;11.3333,12,66.5,Dra;0,0.3333,66,Cep;14,15.6667,66,UMi;23.5833,24,66,Cep;12,13.5,64,Dra;13.5,14.4167" +
  ",63,Dra;23.1667,23.5833,63,Cep;6.1,7,62,Cam;20,20.4167,61.5,Dra;20.5367,20.6,60.9167,Cep;7,7.9667,60,Cam;7.966" +
  "7,8.4167,60,UMa;19.7667,20,59.5,Dra;20,20.5367,59.5,Cep;22.8667,23.1667,59.0833,Cep;0,2.4333,58.5,Cas;19.4167," +
  "19.7667,58,Dra;1.7,1.9083,57.5,Cas;2.4333,3.1,57,Cas;3.1,3.1667,57,Cam;22.3167,22.8667,56.25,Cep;5,6.1,56,Cam;" +
  "14.0333,14.4167,55.5,UMa;14.4167,19.4167,55.5,Dra;3.1667,3.3333,55,Cam;22.1333,22.3167,55,Cep;20.6,21.9667,54." +
  "8333,Cep;0,1.7,54,Cas;6.1,6.5,54,Lyn;12.0833,13.5,53,UMa;15.25,15.75,53,Dra;21.9667,22.1333,52.75,Cep;3.3333,5" +
  ",52.5,Cam;22.8667,23.3333,52.5,Cas;15.75,17,51.5,Dra;2.0417,2.5167,50.5,Per;17,18.2333,50.5,Dra;0,1.3667,50,Ca" +
  "s;1.3667,1.6667,50,Per;6.5,6.8,50,Lyn;23.3333,24,50,Cas;13.5,14.0333,48.5,UMa;0,1.1167,48,Cas;23.5833,24,48,Ca" +
  "s;18.175,18.2333,47.5,Her;18.2333,19.0833,47.5,Dra;19.0833,19.1667,47.5,Cyg;1.6667,2.0417,47,Per;8.4167,9.1667" +
  ",47,UMa;0.1667,0.8667,46,Cas;12,12.0833,45,UMa;6.8,7.3667,44.5,Lyn;21.9083,21.9667,44,Cyg;21.875,21.9083,43.75" +
  ",Cyg;19.1667,19.4,43.5,Cyg;9.1667,10.1667,42,UMa;10.1667,10.7833,40,UMa;15.4333,15.75,40,Boo;15.75,16.3333,40," +
  "Her;9.25,9.5833,39.75,Lyn;0,2.5167,36.75,And;2.5167,2.5667,36.75,Per;19.3583,19.4,36.5,Lyr;4.5,4.6917,36,Per;2" +
  "1.7333,21.875,36,Cyg;21.875,22,36,Lac;6.5333,7.3667,35.5,Aur;7.3667,7.75,35.5,Lyn;0,2,35,And;22,22.8167,35,Lac" +
  ";22.8167,22.8667,34.5,Lac;22.8667,23.5,34.5,And;2.5667,2.7167,34,Per;10.7833,11,34,UMa;12,12.3333,34,CVn;7.75," +
  "9.25,33.5,Lyn;9.25,9.8833,33.5,LMi;0.7167,1.4083,33,And;15.1833,15.4333,33,Boo;23.5,23.75,32.0833,And;12.3333," +
  "13.25,32,CVn;23.75,24,31.3333,And;13.9583,14.0333,30.75,CVn;2.4167,2.7167,30.6667,Tri;2.7167,4.5,30.6667,Per;4" +
  ".5,4.75,30,Aur;18.175,19.3583,30,Lyr;11,12,29,UMa;19.6667,20.9167,29,Cyg;4.75,5.8833,28.5,Aur;9.8833,10.5,28.5" +
  ",LMi;13.25,13.9583,28.5,CVn;0,0.0667,28,And;1.4083,1.6667,28,Tri;5.8833,6.5333,28,Aur;7.8833,8,28,Gem;20.9167," +
  "21.7333,28,Cyg;19.2583,19.6667,27.5,Cyg;1.9167,2.4167,27.25,Tri;16.1667,16.3333,27,CrB;15.0833,15.1833,26,Boo;" +
  "15.1833,16.1667,26,CrB;18.3667,18.8667,26,Lyr;10.75,11,25.5,LMi;18.8667,19.2583,25.5,Lyr;1.6667,1.9167,25,Tri;" +
  "0.7167,0.85,23.75,Psc;10.5,10.75,23.5,LMi;21.25,21.4167,23.5,Vul;5.7,5.8833,22.8333,Tau;0.0667,0.1417,22,And;1" +
  "5.9167,16.0333,22,Ser;5.8833,6.2167,21.5,Gem;19.8333,20.25,21.25,Vul;18.8667,19.25,21.0833,Vul;0.1417,0.85,21," +
  "And;20.25,20.5667,20.5,Vul;7.8083,7.8833,20,Gem;20.5667,21.25,19.5,Vul;19.25,19.8333,19.1667,Vul;3.2833,3.3667" +
  ",19,Ari;18.8667,19,18.5,Sge;5.7,5.7667,18,Ori;6.2167,6.3083,17.5,Gem;19,19.8333,16.1667,Sge;4.9667,5.3333,16,T" +
  "au;15.9167,16.0833,16,Her;19.8333,20.25,15.75,Sge;4.6167,4.9667,15.5,Tau;5.3333,5.6,15.5,Tau;12.8333,13.5,15,C" +
  "om;17.25,18.25,14.3333,Her;11.8667,12.8333,14,Com;7.5,7.8083,13.5,Gem;16.75,17.25,12.8333,Her;0,0.1417,12.5,Pe" +
  "g;5.6,5.7667,12.5,Tau;7,7.5,12.5,Gem;21.1167,21.3333,12.5,Peg;6.3083,6.9333,12,Gem;18.25,18.8667,12,Her;20.875" +
  ",21.05,11.8333,Del;21.05,21.1167,11.8333,Peg;11.5167,11.8667,11,Leo;6.2417,6.3083,10,Ori;6.9333,7,10,Gem;7.808" +
  "3,7.925,10,Cnc;23.8333,24,10,Peg;1.6667,3.2833,9.9167,Ari;20.1417,20.3,8.5,Del;13.5,15.0833,8,Boo;22.75,23.833" +
  "3,7.5,Peg;7.925,9.25,7,Cnc;9.25,10.75,7,Leo;18.25,18.6622,6.25,Oph;18.6622,18.8667,6.25,Aql;20.8333,20.875,6,D" +
  "el;7,7.0167,5.5,CMi;18.25,18.425,4.5,Ser;16.0833,16.75,4,Her;18.25,18.425,3,Oph;21.4667,21.6667,2.75,Peg;0,2,2" +
  ",Psc;18.5833,18.8667,2,Ser;20.3,20.8333,2,Del;20.8333,21.3333,2,Equ;21.3333,21.4667,2,Peg;22,22.75,2,Peg;21.66" +
  "67,22,1.75,Peg;7.0167,7.2,1.5,CMi;3.5833,4.6167,0,Tau;4.6167,4.6667,0,Ori;7.2,8.0833,0,CMi;14.6667,15.0833,0,V" +
  "ir;17.8333,18.25,0,Oph;2.65,3.2833,-1.75,Cet;3.2833,3.5833,-1.75,Tau;15.0833,16.2667,-3.25,Ser;4.6667,5.0833,-" +
  "4,Ori;5.8333,6.2417,-4,Ori;17.8333,17.9667,-4,Ser;18.25,18.5833,-4,Ser;18.5833,18.8667,-4,Aql;22.75,23.8333,-4" +
  ",Psc;10.75,11.5167,-6,Leo;11.5167,11.8333,-6,Vir;0,0.3333,-7,Psc;23.8333,24,-7,Psc;14.25,14.6667,-8,Vir;15.916" +
  "7,16.2667,-8,Oph;20,20.5333,-9,Aql;21.3333,21.8667,-9,Aqr;17.1667,17.9667,-10,Oph;5.8333,8.0833,-11,Mon;4.9167" +
  ",5.0833,-11,Eri;5.0833,5.8333,-11,Ori;8.0833,8.3667,-11,Hya;9.5833,10.75,-11,Sex;11.8333,12.8333,-11,Vir;17.58" +
  "33,17.6667,-11.6667,Oph;18.8667,20,-12.0333,Aql;4.8333,4.9167,-14.5,Eri;20.5333,21.3333,-15,Aqr;17.1667,18.25," +
  "-16,Ser;18.25,18.8667,-16,Sct;8.3667,8.5833,-17,Hya;16.2667,16.375,-18.25,Oph;8.5833,9.0833,-19,Hya;10.75,10.8" +
  "333,-19,Crt;16.2667,16.375,-19.25,Sco;15.6667,15.9167,-20,Lib;12.5833,12.8333,-22,Crv;12.8333,14.25,-22,Vir;9." +
  "0833,9.75,-24,Hya;1.6667,2.65,-24.3833,Cet;2.65,3.75,-24.3833,Eri;10.8333,11.8333,-24.5,Crt;11.8333,12.5833,-2" +
  "4.5,Crv;14.25,14.9167,-24.5,Lib;16.2667,16.75,-24.5833,Oph;0,1.6667,-25.5,Cet;21.3333,21.8667,-25.5,Cap;21.866" +
  "7,23.8333,-25.5,Aqr;23.8333,24,-25.5,Cet;9.75,10.25,-26.5,Hya;4.7,4.8333,-27.25,Eri;4.8333,6.1167,-27.25,Lep;2" +
  "0,21.3333,-28,Cap;10.25,10.5833,-29.1667,Hya;12.5833,14.9167,-29.5,Hya;14.9167,15.6667,-29.5,Lib;15.6667,16,-2" +
  "9.5,Sco;4.5833,4.7,-30,Eri;16.75,17.6,-30,Oph;17.6,17.8333,-30,Sgr;10.5833,10.8333,-31.1667,Hya;6.1167,7.3667," +
  "-33,CMa;12.25,12.5833,-33,Hya;10.8333,12.25,-35,Hya;3.5,3.75,-36,For;8.3667,9.3667,-36.75,Pyx;4.2667,4.5833,-3" +
  "7,Eri;17.8333,19.1667,-37,Sgr;21.3333,23,-37,PsA;23,23.3333,-37,Scl;3,3.5,-39.5833,For;9.3667,11,-39.75,Ant;0," +
  "1.6667,-40,Scl;1.6667,3,-40,For;3.8667,4.2667,-40,Eri;23.3333,24,-40,Scl;14.1667,14.9167,-42,Cen;15.6667,16,-4" +
  "2,Lup;16,16.4208,-42,Sco;4.8333,5,-43,Cae;5,6.5833,-43,Col;8,8.3667,-43,Pup;3.4167,3.8667,-44,Eri;16.4208,17.8" +
  "333,-45.5,Sco;17.8333,19.1667,-45.5,CrA;19.1667,20.3333,-45.5,Sgr;20.3333,21.3333,-45.5,Mic;3,3.4167,-46,Eri;4" +
  ".5,4.8333,-46.5,Cae;15.3333,15.6667,-48,Lup;0,2.3333,-48.1667,Phe;2.6667,3,-49,Eri;4.0833,4.2667,-49,Hor;4.266" +
  "7,4.5,-49,Cae;21.3333,22,-50,Gru;6,8,-50.75,Pup;8,8.1667,-50.75,Vel;2.4167,2.6667,-51,Eri;3.8333,4.0833,-51,Ho" +
  "r;0,1.8333,-51.5,Phe;6,6.1667,-52.5,Car;8.1667,8.45,-53,Vel;3.5,3.8333,-53.1667,Hor;3.8333,4,-53.1667,Dor;0,1." +
  "5833,-53.5,Phe;2.1667,2.4167,-54,Eri;4.5,5,-54,Pic;15.05,15.3333,-54,Lup;8.45,8.8333,-54.5,Vel;6.1667,6.5,-55," +
  "Car;11.8333,12.8333,-55,Cen;14.1667,15.05,-55,Lup;15.05,15.3333,-55,Nor;4,4.3333,-56.5,Dor;8.8333,11,-56.5,Vel" +
  ";11,11.25,-56.5,Cen;17.5,18,-57,Ara;18,20.3333,-57,Tel;22,23.3333,-57,Gru;3.2,3.5,-57.5,Hor;5,5.5,-57.5,Pic;6." +
  "5,6.8333,-58,Car;0,1.3333,-58.5,Phe;1.3333,2.1667,-58.5,Eri;23.3333,24,-58.5,Phe;4.3333,4.5833,-59,Dor;15.3333" +
  ",16.4208,-60,Nor;20.3333,21.3333,-60,Ind;5.5,6,-61,Pic;15.1667,15.3333,-61,Cir;16.4208,16.5833,-61,Ara;14.9167" +
  ",15.1667,-63.5833,Cir;16.5833,16.75,-63.5833,Ara;6,6.8333,-64,Pic;6.8333,9.0333,-64,Car;11.25,11.8333,-64,Cen;" +
  "11.8333,12.8333,-64,Cru;12.8333,14.5333,-64,Cen;13.5,13.6667,-65,Cir;16.75,16.8333,-65,Ara;2.1667,3.2,-67.5,Ho" +
  "r;3.2,4.5833,-67.5,Ret;14.75,14.9167,-67.5,Cir;16.8333,17.5,-67.5,Ara;17.5,18,-67.5,Pav;22,23.3333,-67.5,Tuc;4" +
  ".5833,6.5833,-70,Dor;13.6667,14.75,-70,Cir;14.75,17,-70,TrA;0,1.3333,-75,Tuc;3.5,4.5833,-75,Hyi;6.5833,9.0333," +
  "-75,Vol;9.0333,11.25,-75,Car;11.25,13.6667,-75,Mus;18,21.3333,-75,Pav;21.3333,23.3333,-75,Ind;23.3333,24,-75,T" +
  "uc;0.75,1.3333,-76,Tuc;0,3.5,-82.5,Hyi;7.6667,13.6667,-82.5,Cha;13.6667,18,-82.5,Aps;3.5,7.6667,-85,Men;0,24,-" +
  "90,Oct";
var CON_NAM = "And=Andromeda;Ant=Antlia;Aps=Apus;Aqr=Aquarius;Aql=Aquila;Ara=Ara;Ari=Aries;Aur=Auriga;Boo=Boötes;Cae=Caelum;C" +
  "am=Camelopardalis;Cnc=Cancer;CVn=Canes Venatici;CMa=Canis Major;CMi=Canis Minor;Cap=Capricornus;Car=Carina;Cas" +
  "=Cassiopeia;Cen=Centaurus;Cep=Cepheus;Cet=Cetus;Cha=Chamaleon;Cir=Circinus;Col=Columba;Com=Coma Berenices;CrA=" +
  "Corona Australis;CrB=Corona Borealis;Crv=Corvus;Crt=Crater;Cru=Crux;Cyg=Cygnus;Del=Delphinus;Dor=Dorado;Dra=Dr" +
  "aco;Equ=Equuleus;Eri=Eridanus;For=Fornax;Gem=Gemini;Gru=Grus;Her=Hercules;Hor=Horologium;Hya=Hydra;Hyi=Hydrus;" +
  "Ind=Indus;Lac=Lacerta;Leo=Leo;LMi=Leo Minor;Lep=Lepus;Lib=Libra;Lup=Lupus;Lyn=Lynx;Lyr=Lyra;Men=Mensa;Mic=Micr" +
  "oscopium;Mon=Monoceros;Mus=Musca;Nor=Norma;Oct=Octans;Oph=Ophiucus;Ori=Orion;Pav=Pavo;Peg=Pegasus;Per=Perseus;" +
  "Phe=Phoenix;Pic=Pictor;Psc=Pisces;PsA=Pisces Austrinus;Pup=Puppis;Pyx=Pyxis;Ret=Reticulum;Sge=Sagitta;Sgr=Sagi" +
  "ttarius;Sco=Scorpius;Scl=Sculptor;Sct=Scutum;Ser=Serpens;Sex=Sextans;Tau=Taurus;Tel=Telescopium;Tri=Triangulum" +
  ";TrA=Triangulum Australe;Tuc=Tucana;UMa=Ursa Major;UMi=Ursa Minor;Vel=Vela;Vir=Virgo;Vol=Volans;Vul=Vulpecula";
var CONS = null, CONN = {};
function conOf(ra, dec) {   // ra, dec J2000 in radians -> constellation name
  if (!CONS) { CONS = CON_TAB.split(";"); for (var i = 0; i < CONS.length; i++) { var a = CONS[i].split(","); CONS[i] = [+a[0], +a[1], +a[2], a[3]]; }
    var nn = CON_NAM.split(";"); for (i = 0; i < nn.length; i++) { var p = nn[i].split("="); CONN[p[0]] = p[1]; } }
  var t = -1.25, as = Math.PI / 648000;   // precession J2000 -> B1875 (IAU 1976, Meeus 21.4)
  var ze = (2306.2181 * t + 0.30188 * t * t + 0.017998 * t * t * t) * as, z = (2306.2181 * t + 1.09468 * t * t + 0.018203 * t * t * t) * as,
      th = (2004.3109 * t - 0.42665 * t * t - 0.041833 * t * t * t) * as;
  var A = Math.cos(dec) * Math.sin(ra + ze), B = Math.cos(th) * Math.cos(dec) * Math.cos(ra + ze) - Math.sin(th) * Math.sin(dec),
      Cc = Math.sin(th) * Math.cos(dec) * Math.cos(ra + ze) + Math.cos(th) * Math.sin(dec);
  var r = ((Math.atan2(A, B) + z) * 12 / Math.PI + 48) % 24, d = Math.asin(Cc) * 180 / Math.PI;
  for (var i = 0; i < CONS.length; i++) { var c = CONS[i]; if (d >= c[2] && r >= c[0] && r < c[1]) return CONN[c[3]] || c[3]; }
  return null;
}

// Comet position and magnitude (J2000 RA/Dec)
function geo(c, jd) {
  var dt = jd - c.T, r, nu, i, M, E, x1, y1;
  if (Math.abs(c.e - 1) < 1e-4) {                       // parabolic (Barker)
    var W = 3 * K / Math.SQRT2 * dt / Math.pow(c.q, 1.5), Y = Math.pow(W / 2 + Math.sqrt(W * W / 4 + 1), 1 / 3);
    var s = Y - 1 / Y; nu = 2 * Math.atan(s); r = c.q * (1 + s * s);
  } else if (c.e < 1) {                                 // elliptic
    var a = c.q / (1 - c.e); M = (K * dt / Math.pow(a, 1.5)) % (2 * Math.PI);
    if (M > Math.PI) M -= 2 * Math.PI; if (M < -Math.PI) M += 2 * Math.PI;
    E = c.e > 0.8 ? (M >= 0 ? Math.PI : -Math.PI) : M;
    for (i = 0; i < 50; i++) { var dE = (E - c.e * Math.sin(E) - M) / (1 - c.e * Math.cos(E)); E -= dE; if (Math.abs(dE) < 1e-10) break; }
    x1 = a * (Math.cos(E) - c.e); y1 = a * Math.sqrt(1 - c.e * c.e) * Math.sin(E);
    r = Math.sqrt(x1 * x1 + y1 * y1); nu = Math.atan2(y1, x1);
  } else {                                              // hyperbolic
    var ah = c.q / (c.e - 1); M = K * dt / Math.pow(ah, 1.5);
    E = (M < 0 ? -1 : 1) * Math.log(2 * Math.abs(M) / c.e + 1.8);
    for (i = 0; i < 50; i++) { var dH = (c.e * sinh(E) - E - M) / (c.e * cosh(E) - 1); E -= dH; if (Math.abs(dH) < 1e-10) break; }
    x1 = ah * (c.e - cosh(E)); y1 = ah * Math.sqrt(c.e * c.e - 1) * sinh(E);
    r = Math.sqrt(x1 * x1 + y1 * y1); nu = Math.atan2(y1, x1);
  }
  var u = c.w + nu, cO = Math.cos(c.O), sO = Math.sin(c.O), ci = Math.cos(c.i);
  var hx = r * (cO * Math.cos(u) - sO * Math.sin(u) * ci), hy = r * (sO * Math.cos(u) + cO * Math.sin(u) * ci), hz = r * Math.sin(u) * Math.sin(c.i);
  var S = sunGeo(jd), sx = S.R * Math.cos(S.lon), sy = S.R * Math.sin(S.lon);   // Sun from Earth
  var dx = hx + sx, dy = hy + sy, dz = hz, d = Math.sqrt(dx * dx + dy * dy + dz * dz);
  var X = dx, Yq = dy * Math.cos(EPS) - dz * Math.sin(EPS), Z = dy * Math.sin(EPS) + dz * Math.cos(EPS);
  return { r: r, d: d, ra: Math.atan2(Yq, X), dec: Math.asin(Z / d),
           el: Math.acos((sx * dx + sy * dy) / (S.R * d)) / D2R, mag: c.H + 5 * log10(d) + 2.5 * c.G * log10(r) };
}
// Comet elements (COBS, ACP file or MPC)
var useLocal = ELEMENTS == "ACP" && fso.FileExists(COMET_FILE), elSrc = useLocal ? "ACP" : (ELEMENTS == "MPC" ? "MPC" : "COBS");
// Comet list for a night other than tonight: ACP's comet database only (COBS values describe tonight)
var MAINMODE = !(qs("chart") || qs("month") || qs("sky") || qs("obs") || qs("status") || qs("sched")), OTHER = false;
if (MAINMODE && qs("date") != "") {
  var nl0 = new Date(new Date().getTime() + Site.utcOffset * 36e5); if (nl0.getUTCHours() < 12) nl0 = new Date(nl0.getTime() - 864e5);
  OTHER = qs("date") != nl0.getUTCFullYear() + "-" + p2(nl0.getUTCMonth() + 1) + "-" + p2(nl0.getUTCDate());
}
var elFile = useLocal ? COMET_FILE : CACHE_DIR + (elSrc == "COBS" ? "cobs_elements.txt" : "CometEls_cache.txt");
function elementLines() {
  var t = useLocal ? readText(COMET_FILE) : cached(elSrc + " elements", elSrc == "COBS" ? COBS_EL : MPC_URL, elFile, EL_HOURS, REFRESH);
  if (!t && !useLocal && fso.FileExists(COMET_FILE)) { useLocal = true; elSrc = "ACP"; t = readText(COMET_FILE); }   // offline: ACP's file
  if (useLocal) SRC.push({ name: "ACP elements", url: COMET_FILE, state: t ? "file" : "missing", error: "", date: t ? new Date(fso.GetFile(COMET_FILE).DateLastModified).getTime() : null });
  return t ? t.split(/\r?\n/) : [];
}
function parseEl(L) {
  if (L.length < 102 || !/^\d{4} \d\d [ \d]\d\.\d/.test(L.substr(14, 12))) return null;   // comet 1-line format only
  var H = parseFloat(L.substr(91, 4)), G = parseFloat(L.substr(96, 4)); if (isNaN(H)) return null; if (isNaN(G)) G = 4;
  var c = { T: jdCal(+L.substr(14, 4), +L.substr(19, 2), parseFloat(L.substr(22, 7))), q: parseFloat(L.substr(30, 9)),
            e: parseFloat(L.substr(41, 8)), w: parseFloat(L.substr(51, 8)) * D2R, O: parseFloat(L.substr(61, 8)) * D2R,
            i: parseFloat(L.substr(71, 8)) * D2R, H: H, G: G, name: L.substr(102, 56).replace(/\s+$/, ""), line: L };
  c.key = key(c.name);
  for (var k in { T: 1, q: 1, e: 1, w: 1, O: 1, i: 1 }) if (!isFinite(c[k])) return null;
  if (c.q <= 0 || c.e < 0) return null;
  return c;
}
function out(o) { Response.ContentType = "application/json"; Response.Expires = -1; Response.Write(js(o)); Response.End(); }

// ================= Status =================
if (qs("status") == "1") {
  try {   // delete old observation files (one per comet looked at)
    for (var en = new Enumerator(fso.GetFolder(CACHE_DIR).Files); !en.atEnd(); en.moveNext()) { var fo0 = en.item();
      if (/^cobs_obs_/i.test(fo0.Name) && (new Date() - new Date(fo0.DateLastModified)) / 864e5 > OBS_KEEP_DAYS) fo0.Delete(); }
  } catch (e) {}
  var F = [["Comet elements (ACP)", COMET_FILE], ["Comet database (ACP)", ASCOM_DIR + "MPCCOMET\\MPCCOMET.mdb"],
           ["Minor planets (ACP)", ASCOM_DIR + "MPCORB\\MPCORB.dat"], ["Minor planet database (ACP)", ASCOM_DIR + "MPCORB\\MPCORB.mdb"],
           ["COBS elements", CACHE_DIR + "cobs_elements.txt"], ["COBS magnitudes", CACHE_DIR + "cobs_list.json"],
           ["Sky Chart stars", SKY_DIR + "stars.txt"]], st = [];
  for (var i = 0; i < F.length; i++) { var ex = fso.FileExists(F[i][1]), fo = ex ? fso.GetFile(F[i][1]) : null;
    st.push({ name: F[i][0], ok: ex, date: ex ? new Date(fo.DateLastModified).getTime() : null, size: ex ? fo.Size : 0 }); }
  out({ files: st, elements: ELEMENTS });
}

// ================= Scheduler targets (running Scheduler, else SchedulerData.mdb read-only) =================
if (qs("sched") == "1") {
  var TG = [], sSrc = "", sErr = "";
  try {
    var SDB = null;
    try { if (Scheduler.Available) { SDB = Scheduler.Database; sSrc = "Scheduler"; } } catch (e) {}
    if (SDB) {
      var lst = function (c) { var a = []; for (var i = 0; i < c.Count; i++) a.push(c.Item(i)); return a; };
      var PJ = lst(SDB.Projects());
      for (var a = 0; a < PJ.length; a++) { var PN = lst(PJ[a].Plans);
        for (var b = 0; b < PN.length; b++) { var OB = lst(PN[b].Observations);
          for (var c2 = 0; c2 < OB.length; c2++) TG.push({ n: String(OB[c2].Name), plan: String(PN[b].Name), proj: String(PJ[a].Name),
            ra: +OB[c2].RA * 15, dec: +OB[c2].Dec, done: OB[c2].Status == 2 || PN[b].Status == 3, off: PN[b].Status == 5 || !!PJ[a].Disabled }); } }
    } else {
      var mdb = SCHED_DB; if (!fso.FileExists(mdb) && fso.FileExists(mdb.replace(" (x86)", ""))) mdb = mdb.replace(" (x86)", "");
      if (!fso.FileExists(mdb)) throw new Error("Scheduler not running and " + mdb + " not found (SCHED_DB)");
      var cn = new ActiveXObject("ADODB.Connection"); cn.Open("Provider=Microsoft.Jet.OLEDB.4.0;Data Source=" + mdb + ";Mode=Read;"); sSrc = "SchedulerData.mdb";
      try {
        var rs = cn.Execute("SELECT o.[Name] AS N, o.[Status] AS OS, o.[RightAscension] AS RA, o.[Declination] AS DE, p.[Name] AS PN, p.[Status] AS PS, j.[Name] AS JN, j.[Disabled] AS JD " +
          "FROM ([Observation] AS o INNER JOIN [Plan] AS p ON o.[PlanID] = p.[ID]) INNER JOIN [Project] AS j ON p.[ProjectID] = j.[ID]");
        while (!rs.EOF) { var v = function (n) { return rs.Fields.Item(n).Value; };
          TG.push({ n: String(v("N")), plan: String(v("PN")), proj: String(v("JN")), ra: +v("RA") * 15, dec: +v("DE"), done: v("OS") == 2 || v("PS") == 3, off: v("PS") == 5 || !!v("JD") });
          rs.MoveNext(); }
        rs.Close();
      } finally { cn.Close(); }
    }
  } catch (e) { sErr = e.message || e.description || String(e); }
  for (var i = 0; i < TG.length; i++) TG[i].key = key(TG[i].n);
  out({ ok: !sErr, src: sSrc, error: sErr, targets: TG });
}

// ================= COBS observations for one comet =================
var OBS = qs("obs");
if (OBS != "") {
  var back = q("back", 60), from = new Date(new Date().getTime() - back * 864e5);
  var fd = from.getUTCFullYear() + "-" + p2(from.getUTCMonth() + 1) + "-" + p2(from.getUTCDate()) + " 00:00";
  var t = cached("COBS observations " + OBS, COBS_OBS + "&des=" + encodeURIComponent(OBS) + "&from_date=" + encodeURIComponent(fd),
                 CACHE_DIR + "cobs_obs_" + OBS.replace(/[^A-Za-z0-9]/g, "") + ".json", COBS_HOURS, REFRESH), pts = [];
  if (t) { var ob = t.split(/"obs_date"\s*:\s*"/);     // chunk i: date ... magnitude; the obs type ends chunk i-1
    for (var i = 1; i < ob.length; i++) { var mg = /"magnitude"\s*:\s*"?(-?[\d.]+)/.exec(ob[i]), ty = /"type"\s*:\s*"(\w)"\s*,?\s*$/.exec(ob[i - 1]);
      if (mg) pts.push([ob[i].substr(0, 16), parseFloat(mg[1]), ty ? ty[1] : ""]); } }
  out({ des: OBS, ok: !!t, obs: pts, sources: SRC });
}


// ---- Shared: positions and angles ----
function moonEq(jd) { return ecl2eq(moonLon(jd), moonLat(jd)); }
function sepR(a1, d1, a2, d2) {   // radians in and out
  return Math.acos(Math.max(-1, Math.min(1, Math.sin(d1) * Math.sin(d2) + Math.cos(d1) * Math.cos(d2) * Math.cos(a1 - a2))));
}
function paR(a1, d1, a2, d2) {    // position angle of point 2 seen from point 1 (deg, N through E)
  var x = Math.sin(a2 - a1) * Math.cos(d2), y = Math.cos(d1) * Math.sin(d2) - Math.sin(d1) * Math.cos(d2) * Math.cos(a2 - a1);
  return (Math.atan2(x, y) / D2R + 360) % 360;
}
function localNow() { return new Date(new Date().getTime() + Site.utcOffset * 36e5); }
function tonightNoon() {          // local noon that starts the night of date= (default tonight; before noon: last night)
  var dq = parseDate(qs("date"), null); if (dq) return localMidnight(dq[0], dq[1], dq[2]) + 0.5;
  var n = localNow(), d = [n.getUTCFullYear(), n.getUTCMonth() + 1, n.getUTCDate()];
  var noon = localMidnight(d[0], d[1], d[2]) + 0.5;
  return n.getUTCHours() < 12 ? noon - 1 : noon;
}
function findComet(des) {
  var PK = key(des), ls = elementLines();
  for (var i = 0; i < ls.length; i++) { var x = parseEl(ls[i]); if (x && x.key == PK) return x; }
  return null;
}
function num(re, s) { var m = re.exec(s); return m ? parseFloat(m[1]) : null; }
function str(re, s) { var m = re.exec(s); return m ? m[1] : null; }
function cobsMags() {
  var cobs = {}, t = cached("COBS magnitudes", COBS_LIST, CACHE_DIR + "cobs_list.json", COBS_HOURS, REFRESH);
  if (t) { var parts = t.split(/\{\s*"id"\s*:/);
    for (var i = 1; i < parts.length; i++) { var nm = /"name"\s*:\s*"([^"]+)"/.exec(parts[i]), pdt = /"peak_mag_date"\s*:\s*"([^"]+)"/.exec(parts[i]);
      var cur = num(/"current_mag"\s*:\s*"?(-?[\d.]+)/, parts[i]);
      if (nm && cur !== null) cobs[key(nm[1])] = { mag: cur, peak: num(/"peak_mag"\s*:\s*"?(-?[\d.]+)/, parts[i]), peakDate: pdt ? pdt[1].substr(0, 10) : null }; } }
  return cobs;
}

// ================= Month events =================
if (qs("month") != "") {
  var mm = /^(\d{4})-(\d{2})$/.exec(qs("month")); if (!mm) out({ error: "month must be YYYY-MM" });
  var Y = +mm[1], M = +mm[2], JD0 = localMidnight(Y, M, 1), nd = new Date(Date.UTC(Y, M, 0)).getUTCDate(), JD1 = localMidnight(Y, M, nd) + 1;
  var events = [];
  function addEv(jd, type, title, note) { events.push({ date: fmt(jd), jd: jd, type: type, title: title, note: note }); }
  var PH = [[0, "New Moon"], [90, "First Quarter"], [180, "Full Moon"], [270, "Last Quarter"]];
  function w180(x) { return ((x + 540) % 360) - 180; }
  for (var dd = 0; dd < nd; dd++) for (var k = 0; k < 4; k++) {
    var a = JD0 + dd, b = a + 1, fa = w180(moonElong(a) - PH[k][0]), fb = w180(moonElong(b) - PH[k][0]);
    if (fa < 0 && fb >= 0) { for (var it = 0; it < 25; it++) { var mid = (a + b) / 2; if (w180(moonElong(mid) - PH[k][0]) < 0) a = mid; else b = mid; }
      addEv(a, "moon", PH[k][1], ""); }
  }
  for (var i = 0; i < SHOWERS.length; i++) if (SHOWERS[i][1] == M) {
    var jd = localMidnight(Y, M, SHOWERS[i][2]);
    addEv(jd, "meteor", SHOWERS[i][0] + " peak", "Moon " + Math.round(50 * (1 - Math.cos(moonElong(jd) * D2R))) + "% lit");
  }
  for (i = 0; i < EXTRA_EVENTS.length; i++) { var e = EXTRA_EVENTS[i][0];
    if (+e.substr(0, 4) == Y && +e.substr(5, 2) == M) addEv(localMidnight(Y, M, +e.substr(8, 2)), "event", EXTRA_EVENTS[i][1], ""); }
  var cobs = cobsMags(), ls = elementLines();
  for (i = 0; i < ls.length; i++) {
    var c = parseEl(ls[i]); if (!c) continue;
    var gm = geo(c, JD0 + nd / 2); if (!isFinite(gm.mag)) continue;
    var cb = cobs[c.key]; if (Math.min(gm.mag, cb ? cb.mag : 99) > MAG) continue;
    if (c.T >= JD0 && c.T < JD1) addEv(c.T, "comet", c.key + " perihelion", "q " + c.q.toFixed(2) + " AU");
    var dPrev = geo(c, JD0 - 1).d, dNow = geo(c, JD0).d;
    for (dd = 1; dd <= nd; dd++) { var dNext = geo(c, JD0 + dd).d;
      if (dNow < dPrev && dNow <= dNext) addEv(JD0 + dd - 1, "comet", c.key + " closest to Earth", dNow.toFixed(2) + " AU");
      dPrev = dNow; dNow = dNext; }
  }
  events.sort(function (a, b) { return a.jd - b.jd; });
  out({ month: qs("month"), events: events, sources: SRC });
}

// ================= Star chart: comet path, chart size, camera field =================
function cameraFov() {
  var SC = 206.265 * CAM_PIX / CAM_FL, F = { scaleH: SC, scaleV: SC, pa: CAMERA_PA, src: "settings", log: null, date: null, fl: CAM_FL, pix: CAM_PIX };
  var dirs = LOG_DIRS.slice(0), files = [];
  if (!dirs.length) { try { dirs.push(String(Util.Prefs.LocalUser.DefaultLogDir)); } catch (e) {}
    try { var wl = ROOT + "\\logs"; if (fso.FolderExists(wl)) dirs.push(wl); } catch (e) {} }
  function walk(p, depth) {
    var f; try { f = fso.GetFolder(p); } catch (e) { return; }
    for (var en = new Enumerator(f.Files); !en.atEnd(); en.moveNext()) { var x = en.item();
      if (/\.log$/i.test(x.Name) && x.Size < 5e6) files.push({ p: x.Path, n: x.Name, mt: new Date(x.DateLastModified).getTime() }); }
    if (depth < 2) for (var ed = new Enumerator(f.SubFolders); !ed.atEnd(); ed.moveNext()) walk(ed.item().Path, depth + 1);
  }
  for (var i = 0; i < dirs.length; i++) walk(dirs[i], 0);
  files.sort(function (a, b) { return b.mt - a.mt; });
  for (i = 0; i < files.length && i < 40; i++) {
    var t = readText(files[i].p); if (!t) continue;
    var re = /True binned plate scales \(arcsec\/pix\): H = ([\d.,]+) V = ([\d.,]+)/g, m, last = null;
    while ((m = re.exec(t))) last = m;
    if (!last) continue;
    var before = t.substring(0, last.index), bm = before.match(/binning = (\d)/g), bin = bm ? +bm[bm.length - 1].replace(/\D/g, "") : 1;
    F.scaleH = parseFloat(last[1].replace(",", ".")) / bin; F.scaleV = parseFloat(last[2].replace(",", ".")) / bin;
    var pm = t.match(/Imager sky position angle is (-?[\d.,]+) deg/g);
    if (pm) F.pa = parseFloat(pm[pm.length - 1].replace(/[^\d.,-]/g, "").replace(",", "."));
    F.src = "log"; F.log = files[i].n; F.date = files[i].mt;
    break;
  }
  // live values when connected: camera pixels (MaxIm through ACP's Camera object), rotator sky PA
  F.px = SENSOR_PX.slice(0); F.pxSrc = "settings";
  try { if (Util.CameraConnected) { var cm = Camera.Camera, cx = +cm.CameraXSize, cy = +cm.CameraYSize, ps = +cm.XPixelSize;
      if (cx > 0 && cy > 0) { F.px = [cx, cy]; F.pxSrc = "camera"; }
      if (ps > 0) { if (F.src != "log") { F.scaleH = F.scaleV = 206.265 * ps / CAM_FL; } F.pix = ps; } } } catch (e) {}
  try { if (Util.RotatorConnected) { var rp = Rotator.Position - Rotator.PABias; try { if (Util.GEMWestOfPier) rp += 180; } catch (e) {}
      F.pa = ((rp % 360) + 360) % 360; F.paSrc = "rotator"; } } catch (e) {}
  if (!F.paSrc) F.paSrc = F.src == "log" ? "log" : "settings";
  F.fl = Math.round(206.265 * F.pix / F.scaleH);   // focal length that matches the plate scale
  F.w = F.scaleH * F.px[0] / 3600; F.h = F.scaleV * F.px[1] / 3600;
  return F;
}

if (qs("chart") != "") {
  var c = findComet(qs("chart"));
  if (!c) out({ error: "No orbital elements for " + key(qs("chart")), sources: SRC });
  // default hour: the comet's best time in that night's darkness
  var noon = tonightNoon(), best = noon + 0.5, bAlt = -99;
  for (var s = 0; s <= 96; s++) { var jt = noon + s / 96; if (sunAlt(jt) > SUN_ALT) continue;
    var g0 = geo(c, jt), a0 = altOf(g0.ra, g0.dec, jt); if (a0 > bAlt) { bAlt = a0; best = jt; } }
  var autoHour = +fmt(Math.round(best * 24) / 24).substr(11, 2), hr = Math.round(q("hour", autoHour)) % 24;
  var start = noon - 0.5 + hr / 24 + (hr < 12 ? 1 : 0);
  var span = Math.round(Math.max(1, Math.min(PATH_MAX_DAYS * 24, q("span", PATH_DAYS * 24)))), H = [];
  for (var h = 0; h <= span; h++) H.push(geo(c, start + h / 24));
  var daily = span >= 48;
  var tick = daily ? 24 * Math.max(1, Math.ceil(span / 24 / 12)) : [1, 1, 2, 3, 3, 6, 6, 12, 12][Math.min(8, Math.floor(span / 5))];
  var stepH = Math.max(1, Math.floor(span / 240)), path = [];
  for (h = 0; h <= span; h += stepH) { var gp = H[h], jd = start + h / 24;
    path.push({ ra: (gp.ra / D2R + 360) % 360, dec: gp.dec / D2R, tick: h % tick == 0, label: h % tick == 0 ? fmt(jd) : "",
                alt: h % tick == 0 ? Math.round(altOf(gp.ra, gp.dec, jd)) : null, mag: h % tick == 0 ? Math.round(gp.mag * 10) / 10 : null }); }
  // chart centre: middle of the path's extent; chart = twice the area of the field's bounding box
  var vx = 0, vy = 0, vz = 0;
  for (i = 0; i < path.length; i++) { var ra = path[i].ra * D2R, de = path[i].dec * D2R; vx += Math.cos(de) * Math.cos(ra); vy += Math.cos(de) * Math.sin(ra); vz += Math.sin(de); }
  var a0c = Math.atan2(vy, vx), d0c = Math.atan2(vz, Math.sqrt(vx * vx + vy * vy)), xs = [], ys = [];
  for (i = 0; i < path.length; i++) { var ra2 = path[i].ra * D2R, de2 = path[i].dec * D2R,
      cc = Math.sin(d0c) * Math.sin(de2) + Math.cos(d0c) * Math.cos(de2) * Math.cos(ra2 - a0c);
    xs.push(Math.cos(de2) * Math.sin(ra2 - a0c) / cc); ys.push((Math.cos(d0c) * Math.sin(de2) - Math.sin(d0c) * Math.cos(de2) * Math.cos(ra2 - a0c)) / cc); }
  var mx = (Math.max.apply(null, xs) + Math.min.apply(null, xs)) / 2, my = (Math.max.apply(null, ys) + Math.min.apply(null, ys)) / 2;
  var rho = Math.sqrt(mx * mx + my * my), cA = Math.atan(rho), dC, aC;
  if (rho < 1e-12) { aC = a0c; dC = d0c; } else {
    dC = Math.asin(Math.cos(cA) * Math.sin(d0c) + my * Math.sin(cA) * Math.cos(d0c) / rho);
    aC = a0c + Math.atan2(mx * Math.sin(cA), rho * Math.cos(d0c) * Math.cos(cA) - my * Math.sin(d0c) * Math.sin(cA)); }
  // chart: the path's extent plus a margin, 4:3, at least 1 degree wide
  var ex = (Math.max.apply(null, xs) - Math.min.apply(null, xs)) / D2R, ey = (Math.max.apply(null, ys) - Math.min.apply(null, ys)) / D2R;
  var cw = Math.max(1, ex * 1.4, ey * 1.4 * 4 / 3);
  out({ name: c.name, key: c.key, center: [(aC / D2R + 360) % 360, dC / D2R], width: cw, height: cw * 3 / 4, fov: cameraFov(),
        date: fmt(noon).substr(0, 10), start: fmt(start), hour: hr, autoHour: autoHour, spanHours: span, autoSpan: PATH_DAYS * 24, tickHours: tick,
        path: path, minalt: MINALT, sources: SRC });
}

// ================= Sky Chart data for a region (pan/zoom) =================
if (qs("sky") == "1") {
  var aC = q("ra", 0) * D2R, dC = q("dec", 0) * D2R, rad = Math.min(90, q("r", 10));
  function rows(name) {
    var t = readText(SKY_DIR + name); if (!t) return null;
    var a = t.split("\n"), o = [];
    for (var i = 0; i < a.length; i++) { var s = a[i].replace("\r", ""); if (s.length && s.charAt(0) != ";") o.push(s.split(",")); }
    return o;
  }
  function near(ra, de) { return sepR(aC, dC, ra * D2R, de * D2R) / D2R <= rad; }
  var ST = rows("stars.txt"), CL = rows("conlines.txt"), stars = [], deep = [], lines = [], miss = [];
  if (!ST) miss.push("stars.txt"); else for (i = 0; i < ST.length; i++) if (near(+ST[i][0], +ST[i][1])) stars.push([+ST[i][0], +ST[i][1], +ST[i][2], ST[i][3] || "", ST[i][4] || ""]);
  // deep sky: ngcic.txt is sorted by Dec, so only the Dec band of the view is parsed
  var dt = readText(DEEP_FILE), d0 = dC / D2R - rad, d1 = dC / D2R + rad;
  if (!dt) miss.push("ngcic.txt"); else { var DL = dt.split(/\r?\n/);
    for (i = 0; i < DL.length; i++) { var ln = DL[i]; if (!ln || ln.charAt(0) == ";") continue;
      var a1 = ln.indexOf("|"), de = +ln.substring(a1 + 1, ln.indexOf("|", a1 + 1)); if (de < d0) continue; if (de > d1) break;
      var F = ln.split("|"); if (!near(+F[0], de)) continue;
      deep.push([+F[0], de, F[2], F[3] === "" ? null : +F[3], +F[4] || 0, +F[5] || 0, F[6] === "" ? null : +F[6], F[7], F[8], F[9] || ""]); }
    if (deep.length > DEEP_MAX) { deep.sort(function (x, y) { return (x[3] === null ? 99 : x[3]) - (y[3] === null ? 99 : y[3]); }); deep.length = DEEP_MAX; } }
  if (!CL) miss.push("conlines.txt"); else for (i = 0; i < CL.length; i++) { var l1 = CL[i][1] * 0.015, b1 = CL[i][2] / 100, l2 = CL[i][3] * 0.015, b2 = CL[i][4] / 100;
    if (near(l1, b1) || near(l2, b2)) lines.push([l1, b1, l2, b2]); }
  out({ stars: stars, deep: deep, lines: lines, missing: miss.join(", ") });
}

// ================= Tonight: visible comets =================
var noon = tonightNoon(), sx = crossings(sunAlt, -0.833, noon, 24), sSet = null, sRise = null;
for (var i = 0; i < sx.length; i++) { if (!sx[i].up && sSet === null) sSet = sx[i].jd; if (sx[i].up && sSet !== null && sRise === null) sRise = sx[i].jd; }
var nt0 = (sSet || noon + 0.25) - 0.5 / 24, nt1 = (sRise || noon + 0.75) + 0.5 / 24, NS = Math.ceil((nt1 - nt0) * 1440 / STEP_MIN) + 1;
var T = [], sunA = [], moonA = [];
for (i = 0; i < NS; i++) { var tj = nt0 + i * STEP_MIN / 1440; T.push(tj); sunA.push(Math.round(sunAlt(tj) * 10) / 10); moonA.push(Math.round(moonAlt(tj) * 10) / 10); }
var mid = noon + 0.5, darkFrom = null, darkTo = null;   // mid = middle of astronomical darkness (else local midnight)
for (i = 0; i < NS; i++) if (sunA[i] < SUN_ALT) { if (darkFrom === null) darkFrom = T[i]; darkTo = T[i]; }
if (darkFrom) mid = (darkFrom + darkTo) / 2;
var mEq = moonEq(mid), illum = (1 - Math.cos(moonElong(mid) * D2R)) / 2;

var cobs = OTHER ? {} : cobsMags(), nCobs = 0; for (var z in cobs) nCobs++;
var plan = {}, nPlan = 0, pDate = fmt(noon).substr(0, 10);
var planTxt = OTHER ? null : cached("COBS planner (tonight)", COBS_PLAN + "&date=" + pDate + "&lat=" + LAT + "&long=" + LON + (Site.elev != null ? "&alt=" + Site.elev : ""),
                     CACHE_DIR + "cobs_planner.json", COBS_HOURS, REFRESH || (fso.FileExists(CACHE_DIR + "cobs_planner.json") && readText(CACHE_DIR + "cobs_planner.json").indexOf(pDate) < 0));
var SRCTXT = { 1: "COBS observations, last 30 days", 2: "COBS observations, last year", 3: "all COBS observations", 4: "MPC parameters (few COBS observations)" };
if (planTxt) { var pp = planTxt.split(/"comet_type"\s*:/);
  for (i = 1; i < pp.length; i++) { var x = pp[i], o = { con: str(/"constelation"\s*:\s*"([^"]*)"/, x), trend: str(/"trend"\s*:\s*"([^"]*)"/, x) };
    o.basis = SRCTXT[num(/"orbit_calc_source"\s*:\s*"?(\d+)/, x)] || null;
    var cn = str(/"comet_name"\s*:\s*"([^"]+)"/, x), mp = str(/"mpc_name"\s*:\s*"([^"]+)"/, x);
    if (cn) { plan[key(cn)] = o; nPlan++; } if (mp) plan[key(mp)] = o; } }

var ls = elementLines(), comets = [], total = 0, skipped = 0, hidden = 0, matched = 0;
// comets in ACP's comet database (CometEls.txt, from which MPCCOMET.mdb is built): Scheduler "CT" targets need them
var ACPK = null, at = readText(COMET_FILE);
if (at) { ACPK = {}; var al2 = at.split(/\r?\n/); for (var j3 = 0; j3 < al2.length; j3++) if (al2[j3].length > 102) ACPK[key(al2[j3].substr(102, 56).replace(/\s+$/, ""))] = 1; }
function mpTarget(n) { return "MP " + (n < 100000 ? ("0000" + n).slice(-5) : "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz".charAt(Math.floor(n / 10000) - 10) + ("000" + n % 10000).slice(-4)); }
for (i = 0; i < ls.length; i++) {
  var c = parseEl(ls[i]); if (!c) { if (/\S/.test(ls[i])) skipped++; continue; }
  total++; if (ONLY && c.key != ONLY) continue;
  var gm = geo(c, mid);
  if (!isFinite(gm.mag) || !isFinite(gm.d)) { skipped++; continue; }
  var cb = cobs[c.key], obs = cb ? cb.mag : null;
  if (cb && !cb.seen) { cb.seen = true; matched++; }
  if (!ONLY && Math.min(gm.mag, obs === null ? 99 : obs) > MAG) continue;
  var alt = [], mx = -90, mxAt = null;
  for (var s = 0; s < NS; s++) { var gs = geo(c, T[s]), al = altOf(gs.ra, gs.dec, T[s]); alt.push(Math.round(al * 10) / 10);
    if (sunA[s] < VIS_SUN && al > mx) { mx = al; mxAt = T[s]; } }
  if (mx < MINALT && !ONLY) { hidden++; continue; }
  // rise before and set after the comet's highest point of the night (day: -1, 0 or +1 from the night's date)
  var rsx = crossings(function (j) { var gg = geo(c, j); return altOf(gg.ra, gg.dec, j); }, 0, mxAt - 1, 48), cRise = null, cSet = null;
  for (var k2 = 0; k2 < rsx.length; k2++) { if (rsx[k2].up && rsx[k2].jd <= mxAt) cRise = rsx[k2].jd; if (!rsx[k2].up && rsx[k2].jd > mxAt && cSet === null) cSet = rsx[k2].jd; }
  function rsT(jd) { if (jd === null) return null; var f = fmt(jd), d0 = Date.parse(fmt(noon).substr(0, 10)), d1 = Date.parse(f.substr(0, 10));
    return { t: f.substr(11), day: Math.round((d1 - d0) / 864e5) }; }
  var series = [];
  for (var n = -CURVE_BACK; n <= CURVE_FWD; n++) series.push(Math.round(geo(c, mid + n).mag * 100) / 100);
  var g1 = geo(c, mid + 1 / 24), motion = sepR(gm.ra, gm.dec, g1.ra, g1.dec) / D2R * 3600 / 60, d7 = geo(c, mid + 7).mag - gm.mag;
  var pl = plan[c.key] || {};
  comets.push({ name: c.name, key: c.key, con: pl.con || conOf(gm.ra, gm.dec),
    acp: ACPK ? !!ACPK[c.key] : null, mp: DUAL[c.key] ? mpTarget(DUAL[c.key]) : null, basis: pl.basis || null,
    pred: Math.round(gm.mag * 10) / 10, obs: obs, peak: cb ? cb.peak : null, peakDate: cb ? cb.peakDate : null,
    trend: pl.trend || (Math.abs(d7) < 0.15 ? "steady" : d7 < 0 ? "bright" : "fade"), trendSrc: pl.trend ? "COBS" : "elements", d7: Math.round(d7 * 100) / 100,
    alt: alt, maxAlt: Math.round(mx), maxAt: fmt(mxAt).substr(11), maxNext: fmt(mxAt).substr(0, 10) != fmt(noon).substr(0, 10),
    rise: rsT(cRise), set: rsT(cSet),
    sunEl: Math.round(gm.el), moonEl: Math.round(sepR(gm.ra, gm.dec, mEq.ra, mEq.dec) / D2R),
    motion: Math.round(motion * 100) / 100, pa: Math.round(paR(gm.ra, gm.dec, g1.ra, g1.dec)),
    r: gm.r, delta: gm.d, peri: fmt(c.T).substr(0, 10), seriesStart: -CURVE_BACK, series: series });
}
comets.sort(function (a, b) { return Math.min(a.pred, a.obs === null ? 99 : a.obs) - Math.min(b.pred, b.obs === null ? 99 : b.obs); });

out({ mag: MAG, minalt: MINALT, sunAlt: VIS_SUN, darkSun: SUN_ALT, tonight: fmt(noon).substr(0, 10),
  night: { t0: fmt(nt0), step: STEP_MIN, sun: sunA, moon: moonA, illum: Math.round(illum * 100),
           darkFrom: darkFrom ? fmt(darkFrom).substr(11) : null, darkTo: darkTo ? fmt(darkTo).substr(11) : null,
           now: Math.round((new Date().getTime() / 864e5 + 2440587.5 - nt0) * 1440 / STEP_MIN * 10) / 10 },
  elements: { source: elSrc, count: total, skipped: skipped }, otherNight: OTHER, cobs: { count: nCobs, matched: matched, planner: nPlan },
  hidden: hidden, sources: SRC, comets: comets });

// ---- JSON writer ----
function js(v) {
  if (v === null || v === undefined) return "null";
  var t = typeof v;
  if (t == "number") return isFinite(v) ? String(Math.round(v * 1000) / 1000) : "null";
  if (t == "boolean") return v ? "true" : "false";
  if (t == "string") return '"' + v.replace(/[\\"]/g, "\\$&").replace(/[\x00-\x1f]/g, " ") + '"';
  if (t == "function") return "null";
  var o = [], x;
  if (v instanceof Array) { for (x = 0; x < v.length; x++) o.push(js(v[x])); return "[" + o.join(",") + "]"; }
  for (x in v) if (typeof v[x] != "function") o.push(js(x) + ":" + js(v[x])); return "{" + o.join(",") + "}";
}
%>
