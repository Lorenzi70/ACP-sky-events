//tabs=4
//------------------------------------------------------------------------------
//
// Script:       UpdateComets.js (comets-only copy of UpdateMPCs.js)
// Authors:      Dick Berg <richard.berg@ny.net> (1.0.x), freely adapted from a
//               script by Brian Sheets <brians@fl240.com>
//               1.1: Marco Lorenzi - www.glitteringlights.com
// Version:      1.1.0
// Requires:     ACP 8.0 or later, Windows PowerShell
// Environment:  ACP scripting console (also started from the web UI via arunscript.asp)
//
// Description:  Updates the MPCCOMET and MPCORB databases from the Minor Planet
//               Center and rebuilds the .MDB files in the ASCOM common folder.
//               UpdateComets.js is the same script with COMETS_ONLY = true.
//
// Revision History:
// 01-Feb-19 rab  1.0.0 - Initial edit
// 06-Feb-19 rab  1.0.2 - PowerShell instead of WGet
// 22-Apr-20 rab  1.0.3 - TLS 1.2 for Windows 7 (thanks to Yves Laroche)
// 14-Nov-26 mlo  1.1.0 - Download to a .new file and replace the old file only when the
//                        download is complete, so a failed download keeps the current
//                        database; timeout; skips the rebuild if the .wsf is missing;
//                        comets-only option for the Sky Events & Comets tiddler.
//------------------------------------------------------------------------------

var COMETS_ONLY = true;
var ASCOM = "C:\\Program Files (x86)\\Common Files\\ASCOM\\";
var PSH   = "C:\\Windows\\system32\\WindowsPowerShell\\v1.0\\powershell.exe";
var SETS  = [   // min = smallest size (bytes) accepted as a complete download; wait = timeout (s)
  { name: "comet", url: "https://minorplanetcenter.net/iau/MPCORB/CometEls.txt", dir: "MPCCOMET",
    file: "CometEls.txt", wsf: "MakeCometDB_mod.wsf", min: 50000, wait: 300 },
  { name: "minor planet", url: "https://minorplanetcenter.net/iau/MPCORB/MPCORB.DAT", dir: "MPCORB",
    file: "MPCORB.dat", wsf: "MakeDB_mod.wsf", min: 50000000, wait: 3600 } ];

function main() {
	var FSO = new ActiveXObject("Scripting.FileSystemObject");
	var SH  = new ActiveXObject("WScript.Shell");
	Console.PrintLine("Updating the " + (COMETS_ONLY ? "comet database" : "comet and minor planet databases") +
	                  " from the Minor Planet Center.");
	for (var k = 0; k < (COMETS_ONLY ? 1 : SETS.length); k++) update(SETS[k], FSO, SH);
	Console.PrintLine("");
	Console.PrintLine("Update finished.");
}

function update(s, FSO, SH) {
	var dir = ASCOM + s.dir + "\\", dest = dir + s.file, tmp = dest + ".new", id, t = 0;
	Console.PrintLine("");
	Console.PrintLine("Downloading the " + s.name + " file" + (s.dir == "MPCORB" ? ", this takes a while..." : "..."));
	if (FSO.FileExists(tmp)) FSO.DeleteFile(tmp);
	var cmd = "-NoProfile -Command [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; " +
	          "(New-Object Net.WebClient).DownloadFile('" + s.url + "', '" + tmp + "')";
	try { id = Util.ShellExec(PSH, cmd, 0); }           // 0 = hidden PowerShell window
	catch (e) { Console.PrintLine("...Cannot start PowerShell: " + e.description); return; }
	while (Util.IsTaskActive(id) && t < s.wait) {
		Util.WaitForMilliseconds(5000); t += 5;
		if (t % 30 == 0) Console.PrintLine("...working, " + t + " s");
	}
	if (Util.IsTaskActive(id)) { Console.PrintLine("...Still downloading after " + s.wait + " s, old " + s.file + " kept."); return; }
	if (!FSO.FileExists(tmp) || FSO.GetFile(tmp).Size < s.min) {
		Console.PrintLine("...Download failed or incomplete, old " + s.file + " kept.");
		if (FSO.FileExists(tmp)) FSO.DeleteFile(tmp);
		return;
	}
	if (FSO.FileExists(dest)) FSO.CopyFile(dest, dest + ".bak", true);
	FSO.CopyFile(tmp, dest, true);
	FSO.DeleteFile(tmp);
	Console.PrintLine("...New " + s.file + " installed (" + Math.round(FSO.GetFile(dest).Size / 1024) +
	                  " KB), previous copy kept as " + s.file + ".bak");

	if (!FSO.FileExists(dir + s.wsf)) { Console.PrintLine("...WARNING: " + s.wsf + " not found in " + dir + ", database not rebuilt."); return; }
	Console.PrintLine("...Rebuilding the " + s.name + " database" + (s.dir == "MPCORB" ? ", this takes a while too" : ""));
	SH.CurrentDirectory = dir;
	SH.Run(s.wsf, 1, true);                             // true = wait until the rebuild is done
	Console.PrintLine("...The " + s.name + " database is up to date.");
}
