# Sky Events & Comets for ACP

A web tiddler for the [ACP Observatory Control](https://acpx.dc3.com/) web UI. It combines a sky calendar, tonight's visible comets with a star chart of their path, and a one-click import of a comet into ACP Scheduler.

Author: Marco Lorenzi, [www.glitteringlights.com](https://www.glitteringlights.com). Version 1.5.9 (December 2026).

## About ACP

[ACP Observatory Control](https://acpx.dc3.com/) by DC-3 Dreams is Windows software that runs a robotic or remote observatory. It controls the telescope mount, camera, focuser, rotator, dome or roof and weather safety through ASCOM. It runs imaging plans, and with **ACP Scheduler** it decides by itself what to observe each night. ACP includes a built-in web server with a browser interface. Its pages, called *tiddlers*, can be added and edited by the user. This project is one such add-on: it is installed in ACP's web folder (`C:\Users\Public\Documents\ACP Web Data\Doc Root\ac\`) and appears as a page in the ACP web UI.

## What it does

- **Sky Calendar**: the Moon always, with optional planets. The month's events appear beside it: Moon phases, meteor showers, lunar eclipses and your own dates.
- **Day details**:
  - a twilight bar (hover it for details);
  - Sun, Moon and planet times;
  - daylight-saving changes;
  - lunar eclipses with their times, when they are visible from your site.
- **Visible comets for any night** (up to one month ahead):
  - comets above your minimum altitude between sunset and sunrise;
  - rise and set times, altitude curves, Sun and Moon elongation, motion and position angle.
  
  Orbital elements and magnitudes come from [COBS](https://cobs.si/). ACP's comet file is used only when COBS is unavailable.
- **Star chart of the comet's path**:
  - PinPoint catalogue stars and NGC/IC deep-sky objects;
  - the comet's light curve and night altitude graph;
  - an optional camera frame, taken from the connected camera and rotator or from your defaults.
  
  The comet panel also lists the Scheduler plans that already contain the comet.
- **Add to new plan**: builds RTML 2.3 with the comet's orbital elements and imports it into ACP Scheduler.
- Buttons to download COBS data and to update ACP's comet and minor-planet databases.

## Files

| File | Where it goes |
|---|---|
| `ac/skyevents.html` | `...\ACP Web Data\Doc Root\ac\`: the page shown in the tiddler |
| `ac/skyevents.asp` | same folder: comets, month events, chart data, COBS downloads (JScript) |
| `ac/pinstars.asp` | same folder: PinPoint catalogue stars for the chart (VBScript) |
| `ac/cometplan.asp` | same folder: builds the RTML and imports it into Scheduler |
| `ac/ngcic.txt` | same folder: NGC/IC deep-sky objects (from OpenNGC) |
| `ac/site.asp`, `ac/site.txt` | same folder: site location and time zone. `site.txt` is a **sample**, so edit it |
| `ac/SkyChart/stars.txt` | `...\Doc Root\ac\SkyChart\`: star names and positions (Yale Bright Star Catalogue) |
| `ac/SkyChart/deep.txt` | same folder: deep-sky objects |
| `ac/SkyChart/conlines.txt` | same folder: constellation lines |
| `ac/SkyChart/cnames.txt` | same folder: constellation names |
| `ac/SkyChart/cbounds.txt` | same folder: constellation boundaries |
| `scripts/UpdateMPCs.js` | ACP Scripts folder: updates `CometEls.txt` and `MPCORB.dat` and rebuilds the databases |
| `scripts/UpdateComets.js` | ACP Scripts folder: the same for comets only (quick) |
| `Sky Events tiddler.txt` | the line to paste into the tiddler |

The tiddler creates `ac\cobs\` (downloaded COBS data) and `ac\rtml\` (a copy of every plan sent to Scheduler) by itself.

## Also needed

- `ac\arunscript.asp`: stock ACP page, runs the update scripts.
- ACP Preferences > PinPoint tab: the reference catalogue type and path, used by `pinstars.asp`.
- `ASCOM\MPCCOMET\MakeCometDB_mod.wsf` and `ASCOM\MPCORB\MakeDB_mod.wsf`, for the MPC updates.

## Install

1. Copy everything in `ac/` to `C:\Users\Public\Documents\ACP Web Data\Doc Root\ac\`, keeping the `SkyChart` subfolder. If you already have `site.asp`/`site.txt` or the `SkyChart` data, keep yours.
2. Copy `scripts/UpdateMPCs.js` and `scripts/UpdateComets.js` to the ACP Scripts folder. This replaces the old `UpdateMPCs.js`, and your Utilities tiddler keeps working.
3. Check the settings at the top of the files:
   - **`cometplan.asp`**:
     - `PROJECT`: the Scheduler project for new plans (default "Comets");
     - `FILTERS`: your filter names in wheel order;
     - `DEF`: the default exposure, count, binning and priority.
     
     The Scheduler observer is the logged-in ACP user, who must exist as an Observer in Scheduler.
   - **`skyevents.asp`**:
     - `ELEMENTS`: `COBS`, `ACP` or `MPC`;
     - `SCHED_DB`, `PATH_DAYS`;
     - `CAM_FL`, `CAM_PIX`, `SENSOR_PX`, `CAMERA_PA`: the camera frame defaults;
     - `SHOWERS`, `EXTRA_EVENTS`.
   - **`skyevents.html`**: `MAG`, `ROWS`, `STAR_MAG`, `CHART_W` and the Sky Calendar block.
4. In the ACP web UI (author mode), create a tiddler `Sky Events` with this body:

   ```
   <html><iframe src="/ac/skyevents.html?v=1.5.9" style="width:100%;height:2900px;border:0" title="Sky Events and Comets"></iframe></html>
   ```

5. Open the tiddler, log in and click **Download COBS data now** once.

## Tests after install (logged in to ACP)

- `/ac/site.asp`: site as JSON (check the sign of the longitude)
- `/ac/skyevents.asp?status=1`: data files found
- `/ac/skyevents.asp?mag=12`: tonight's comets
- `/ac/pinstars.asp?ra=290&dec=-19&w=10&h=7&mag=9`: catalogue stars
- `/ac/cometplan.asp?action=rtml&des=10P`: RTML preview, nothing is imported

## Updating

Replace the changed files and raise `?v=` in the tiddler line, so the browser loads the new page.

## Credits and licences

- Code by Marco Lorenzi: MIT, see [LICENSE](LICENSE).
- `UpdateMPCs.js` / `UpdateComets.js`: versions 1.0.x by Dick Berg, adapted from a script by Brian Sheets. Version 1.1 by Marco Lorenzi.
- `ngcic.txt`: from [OpenNGC](https://github.com/mattiaverga/OpenNGC) by Mattia Verga, CC BY-SA 4.0.
- `stars.txt`, `deep.txt`, `conlines.txt`, `cnames.txt`, `cbounds.txt` (in `ac/SkyChart/`, shared with the [Sky Chart](https://github.com/Lorenzi70/ACP-sky-chart) tiddler): from Fourmilab [Your Sky](https://github.com/Fourmilab/YourSky) by John Walker, CC BY-SA 4.0.
- Comet data: [COBS, Comet Observation Database](https://cobs.si/).
