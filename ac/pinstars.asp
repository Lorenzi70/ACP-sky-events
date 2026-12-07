<%@ LANGUAGE="VBSCRIPT" %>
<%
' pinstars.asp - stars from the PinPoint reference catalogue for the Sky Events & Comets chart (Doc Root\ac)
' Uses the catalogue set in ACP Preferences, PinPoint tab (Util.Prefs.ReferenceCatalogType / ReferenceCatalogPath).
'   pinstars.asp?ra=<deg>&dec=<deg>&w=<deg>&h=<deg>&mag=9
' Returns JSON: {"ok":true,"catalog":11,"count":n,"stars":[[ra deg, dec deg, mag],...]}  or  {"ok":false,"error":"..."}
' VBScript because PinPoint needs an automation (SafeArray) image array, which JScript cannot make.
' Marco Lorenzi - www.glitteringlights.com
' Revision History:
' 14-Nov-26 mlo 1.0.0 - Initial version
' 14-Nov-26 mlo 1.0.1 - "Option Explicit" removed (ACP's ASP engine puts its own code first: compile error)
' 14-Nov-26 mlo 1.0.2 - catalogue magnitudes kept in PinPoint's legal ranges (minimum -2..18, maximum 2..20)
' 14-Nov-26 mlo 1.0.3 - exposure start time set to now (UTC), needed for catalogue proper motion

Const MAX_STARS = 6000     ' most stars returned (brightest first)
Const MAX_PIX = 600        ' largest search array side (6 arcmin/pixel, so at most 60 degrees)

Dim sep : sep = Mid(CStr(1.5), 2, 1)                   ' decimal separator of this PC (Italian Windows: ",")
Function Arg(n, d)                                      ' number from the query string, "." decimal point
  Dim v : v = Trim(Request.QueryString(n))
  If v = "" Then Arg = d Else Arg = CDbl(Replace(v, ".", sep))
End Function
Function N(x, k) : N = Replace(CStr(Round(x, k)), sep, ".") : End Function
Function Q(s) : Q = """" & Replace(Replace(s, "\", "\\"), """", "\""") & """" : End Function
Sub Fail(msg)
  Response.ContentType = "application/json"
  Response.Write "{""ok"":false,""error"":" & Q(msg) & "}"
  Response.End
End Sub

Dim ra, de, w, h, mag, nx, ny, A, i, j, PL, cat, path, st, out, cnt
On Error Resume Next
ra = Arg("ra", 0) : de = Arg("dec", 0) : w = Arg("w", 10) : h = Arg("h", 10) : mag = Arg("mag", 9)
If Err.Number <> 0 Then Fail "bad query values"
cat = Util.Prefs.ReferenceCatalogType : path = Util.Prefs.ReferenceCatalogPath
If Err.Number <> 0 Or Trim(path) = "" Then Fail "No reference catalogue in ACP Preferences, PinPoint tab"

nx = Int(w * 10) + 1 : ny = Int(h * 10) + 1          ' 6 arcmin per "pixel"
If nx > MAX_PIX Then nx = MAX_PIX
If ny > MAX_PIX Then ny = MAX_PIX
If nx < 10 Then nx = 10
If ny < 10 Then ny = 10
ReDim A(nx - 1, ny - 1)
For i = 0 To nx - 1 : For j = 0 To ny - 1 : A(i, j) = CLng(0) : Next : Next

Set PL = CreateObject("PinPoint.Plate")
If Err.Number <> 0 Then Fail "PinPoint.Plate cannot be created: " & Err.Description
PL.Catalog = cat
PL.CatalogPath = path
PL.ImageArray = A
PL.ArcsecPerPixelHoriz = 360
PL.ArcsecPerPixelVert = 360
PL.RollAngle = 0
PL.Equinox = 2000
PL.ExposureStartTime = Util.SysUTCDate              ' UTC now: PinPoint applies proper motion to this date
PL.ProjectionType = 1
PL.CatalogExpansion = 0
If mag < 2 Then mag = 2
If mag > 20 Then mag = 20
PL.CatalogMaximumMagnitude = mag
PL.CatalogMinimumMagnitude = -2
PL.RightAscension = ra / 15
PL.Declination = de
If Err.Number <> 0 Then Fail "PinPoint setup failed: " & Err.Description
PL.FindCatalogStars
If Err.Number <> 0 Then Fail "PinPoint catalogue search failed (" & path & "): " & Err.Description

cnt = 0 : out = ""
For Each st In PL.CatalogStars
  If cnt >= MAX_STARS Then Exit For
  If st.Magnitude <= mag Then
    If cnt > 0 Then out = out & ","
    out = out & "[" & N(st.RightAscension * 15, 5) & "," & N(st.Declination, 5) & "," & N(st.Magnitude, 2) & "]"
    cnt = cnt + 1
  End If
Next
Set PL = Nothing
If Err.Number <> 0 Then Fail "Reading the catalogue stars failed: " & Err.Description

Response.ContentType = "application/json"
Response.Expires = -1
Response.Write "{""ok"":true,""catalog"":" & cat & ",""path"":" & Q(path) & ",""mag"":" & N(mag, 1) & ",""count"":" & cnt & ",""stars"":[" & out & "]}"
%>
