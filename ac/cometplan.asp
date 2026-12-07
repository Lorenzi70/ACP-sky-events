<%@ LANGUAGE="JSCRIPT" %>
<%
// cometplan.asp - add a comet to ACP Scheduler as a new Plan (Doc Root\ac, login required)
// Builds RTML 2.3 with the comet's MPC 1-line elements as <OrbitalElements> and imports it with
// DC3.RTML23.Importer, the same path as Scheduler's "Import RTML".
//   ?action=cfg                         -> defaults for the tiddler dialog
//   ?action=rtml&des=...&...            -> preview the RTML only (nothing written to Scheduler)
//   ?action=add&des=...&plan=&filter=&exp=&count=&bin=&minalt=&priority=  -> save RTML and import
// Marco Lorenzi - www.glitteringlights.com
// Revision History:
// 14-Nov-26 mlo 1.0.1 - Scheduler observer taken from the logged-in ACP user (User.Name), not hard-coded
// 15-Nov-26 mlo 1.0.2 - COBS elements read from ac\cobs\ (skyevents.asp 1.3.1)

// ---------------- SETTINGS ----------------
var AC_DIR   = "C:\\Users\\Public\\Documents\\ACP Web Data\\Doc Root\\ac\\";
var RTML_DIR = AC_DIR + "rtml\\";              // saved copies of every imported plan
var EL_CACHE = AC_DIR + "cobs\\cobs_elements.txt";   // written by skyevents.asp
var COBS_EL  = "https://cobs.si/api/elements.api?format=mpc&mag=obs&des=";
var EMAIL      = "";
var PROJECT    = "Comets";                     // created by the import if it does not exist
var FILTERS    = ["L", "R", "G", "B"];         // filter-wheel order, as named in ACP
var DEF = { exp: 120, count: 10, bin: 1, minalt: 25, moondist: 30, moonwidth: 7, priority: 0 };
// ------------------------------------------

var fso = new ActiveXObject("Scripting.FileSystemObject");
function arg(n) {
  var v = ""; try { v = String(Request.Form(n)); } catch (e) {}
  if (v == "" || v == "undefined") v = String(Request.QueryString(n));
  return v == "undefined" ? "" : v;
}
function numArg(n, d) { var f = parseFloat(arg(n)); return isNaN(f) ? d : f; }
function xml(s) { return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;"); }
function key(s) { var m = /^\s*(\d+[PD])/.exec(s); if (m) return m[1]; return s.replace(/\s*\(.*$/, "").replace(/\s+/g, " ").replace(/^\s+|\s+$/g, ""); }
function out(o) {
  var a = []; for (var k in o) a.push('"' + k + '":' + (typeof o[k] == "string" ? '"' + o[k].replace(/[\\"]/g, "\\$&").replace(/\r?\n/g, "\\n").replace(/[\x00-\x1f]/g, " ") + '"' : (o[k] instanceof Array ? '["' + o[k].join('","') + '"]' : String(o[k]))));
  Response.ContentType = "application/json"; Response.Write("{" + a.join(",") + "}");
}
function http(url) {
  try { var x = new ActiveXObject("MSXML2.ServerXMLHTTP.6.0"); x.setTimeouts(5000, 5000, 10000, 20000);
        x.open("GET", url, false); x.send(); return x.status == 200 ? x.responseText : null; } catch (e) { return null; }
}
function findElements(des) {   // cached COBS file first, then a live COBS lookup
  var k = key(des), lines = [], i;
  if (fso.FileExists(EL_CACHE)) { var f = fso.OpenTextFile(EL_CACHE, 1); lines = f.ReadAll().split(/\r?\n/); f.Close(); }
  for (i = 0; i < lines.length; i++) if (lines[i].length > 102 && key(lines[i].substr(102, 56)) == k) return lines[i];
  var t = http(COBS_EL + encodeURIComponent(des)); lines = t ? t.split(/\r?\n/) : [];
  for (i = 0; i < lines.length; i++) if (lines[i].length > 102) return lines[i];
  return null;
}

// Scheduler observer = the logged-in ACP web user (must exist as an Observer in the Scheduler database)
var SCHED_USER = "";
try { SCHED_USER = String(User.Name); } catch (e) {}
if (SCHED_USER == "undefined" || SCHED_USER == "null") SCHED_USER = "";

var action = arg("action");
if (SCHED_USER == "" && action != "") { out({ ok: false, error: "Not logged in to ACP: log in to add comets to Scheduler." }); action = "none"; }
if (action == "cfg") {
  out({ ok: true, user: SCHED_USER, project: PROJECT, filters: FILTERS, exp: DEF.exp, count: DEF.count, bin: DEF.bin,
        minalt: DEF.minalt, priority: DEF.priority });
} else if (action == "rtml" || action == "add") {
  var des = arg("des"), el = des ? findElements(des) : null;
  if (!el) { out({ ok: false, error: "No orbital elements found for '" + des + "'" }); }
  else {
    var name = el.substr(102, 56).replace(/\s+$/, ""), now = new Date();
    var stamp = now.getFullYear() + ("0" + (now.getMonth() + 1)).slice(-2) + ("0" + now.getDate()).slice(-2);
    var plan = arg("plan") || (key(name) + " " + stamp), filt = arg("filter") || FILTERS[0];
    var exp = numArg("exp", DEF.exp), count = Math.max(1, Math.round(numArg("count", DEF.count))), bin = Math.round(numArg("bin", DEF.bin));
    var r = '<?xml version="1.0" encoding="utf-8"?>\r\n' +
      '<RTML xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" version="2.3">\r\n' +
      '  <Contact><User>' + xml(SCHED_USER) + '</User><Email>' + xml(EMAIL) + '</Email></Contact>\r\n' +
      '  <Request>\r\n' +
      '    <ID>' + xml(plan) + '</ID>\r\n' +
      '    <UserName>' + xml(SCHED_USER) + '</UserName>\r\n' +
      '    <Description>' + xml(name + " - added from Sky Events & Comets") + '</Description>\r\n' +
      '    <Project>' + xml(PROJECT) + '</Project>\r\n' +
      '    <Schedule>\r\n' +
      '      <Horizon>' + numArg("minalt", DEF.minalt) + '</Horizon>\r\n' +
      '      <Moon><Distance>' + numArg("moondist", DEF.moondist) + '</Distance><Width>' + numArg("moonwidth", DEF.moonwidth) + '</Width></Moon>\r\n' +
      '      <Priority>' + Math.round(numArg("priority", DEF.priority)) + '</Priority>\r\n' +
      '    </Schedule>\r\n' +
      '    <Target count="1">\r\n' +
      '      <Name>' + xml(key(name)) + '</Name>\r\n' +
      '      <OrbitalElements>' + xml(el) + '</OrbitalElements>\r\n' +
      '      <Picture count="' + count + '">\r\n' +
      '        <Name>' + xml(key(name) + " " + filt) + '</Name>\r\n' +
      '        <ExposureTime>' + exp + '</ExposureTime>\r\n' +
      '        <Binning>' + bin + '</Binning>\r\n' +
      '        <Filter>' + xml(filt) + '</Filter>\r\n' +
      '      </Picture>\r\n' +
      '    </Target>\r\n' +
      '  </Request>\r\n' +
      '</RTML>\r\n';
    if (action == "rtml") { out({ ok: true, plan: plan, rtml: r }); }
    else {
      try {
        if (!fso.FolderExists(RTML_DIR)) fso.CreateFolder(RTML_DIR);
        var file = RTML_DIR + plan.replace(/[^A-Za-z0-9 _.-]/g, "_") + ".rtml", f = fso.CreateTextFile(file, true);
        f.Write(r); f.Close();
        var DB = new ActiveXObject("DC3.Scheduler.Database"); DB.Connect();
        var I = new ActiveXObject("DC3.RTML23.Importer"); I.DB = DB; I.Import(file); DB.Disconnect();
        out({ ok: true, plan: plan, project: PROJECT, file: file });
      } catch (e) { out({ ok: false, error: "Import failed: " + (e.description || e.message || String(e)) }); }
    }
  }
} else if (action != "none") {
  out({ ok: false, error: "Use action=cfg, rtml or add" });
}
%>
