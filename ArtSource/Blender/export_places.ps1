# Turns the Blender renders into the addon's Textures\Places\*.tga (shadows baked in).
$art = 'D:\WoW_Addons\Dev\mockups\XalsXpeditedRoutes\blender'
$out = 'D:\WoW_Addons\Dev\XalsXpeditedRoutes\Textures\Places'
$sp = Join-Path ([IO.Path]::GetTempPath()) 'xxr_places_export'
New-Item -ItemType Directory -Force $out, $sp | Out-Null
$names = 'stable,forge,anvil,fire,mailbox,inn,flight,bank,auction,repair,weapon,class,prof,innsign,w_bow,w_crossbow,w_daggers,w_fist,w_gun,w_axe1,w_mace1,w_sword1,w_polearm,w_staff,w_thrown,w_axe2,w_mace2,w_sword2,p_alchemy,p_blacksmithing,p_cooking,p_enchanting,p_engineering,p_firstaid,p_fishing,p_herbalism,p_leather,p_mining,p_skinning,p_tailoring,vendors,v_general,v_food,v_reagent,v_ammo,petmaster' -split ','
$src = [ordered]@{}
foreach ($n in $names + 'cell_rim' + 'cell_fill') { $src[$n] = [Convert]::ToBase64String([IO.File]::ReadAllBytes("$art\real\$n.png")) }

$page = @'
<!doctype html><meta charset="utf-8"><body><pre id="out">working</pre><script>
const SRC=__SRC__,ICONS=__NAMES__,OUT={};
const load=s=>new Promise((ok,no)=>{const i=new Image();i.onload=()=>ok(i);i.onerror=no;i.src="data:image/png;base64,"+s});
const canvas=s=>{const c=document.createElement("canvas");c.width=c.height=s;const x=c.getContext("2d");x.imageSmoothingQuality="high";return[c,x]};
/* halve until close to the target, so thin edges stay clean */
function shrink(im,size){let cur=im,w=im.width;while(w/2>=size){const[c,x]=canvas(w/2);x.drawImage(cur,0,0,w/2,w/2);cur=c;w/=2}return cur}
const save=(name,c)=>OUT[name]=c.toDataURL("image/png").split(",")[1];
(async()=>{try{
 for(const n of ICONS){const im=await load(SRC[n]);
  for(const[S,tail]of[[128,""],[64,"_s"]]){const[c,x]=canvas(S),w=S*.88,k=w/105;x.shadowColor="rgba(0,0,0,.75)";x.shadowBlur=7*k;x.shadowOffsetY=4*k;x.drawImage(shrink(im,w),(S-w)/2,(S-w)/2,w,w);save("Icon_"+n+tail,c)}}
 for(const[n,file]of[["cell_rim","Rim"],["cell_fill","Fill"]]){const im=await load(SRC[n]);for(const[S,tail]of[[128,""],[64,"_s"]]){const[c,x]=canvas(S);x.drawImage(shrink(im,S),0,0,S,S);save(file+tail,c)}}
 {const[c,x]=canvas(128),r=.74*64;x.shadowColor="#fff";x.shadowBlur=14;x.fillStyle="#fff";x.beginPath();for(let i=0;i<6;i++){const a=Math.PI/6+i*Math.PI/3;x[i?"lineTo":"moveTo"](64+Math.cos(a)*r,64+Math.sin(a)*r)}x.closePath();x.fill();save("Glow",c)}
 {const[c,x]=canvas(64),g=x.createRadialGradient(32,32,0,32,32,32);g.addColorStop(0,"rgba(255,244,222,1)");g.addColorStop(.55,"rgba(255,244,222,.45)");g.addColorStop(1,"rgba(255,244,222,0)");x.fillStyle=g;x.fillRect(0,0,64,64);save("Halo",c)}
 {const[c,x]=canvas(32);x.fillStyle="#000";x.beginPath();x.arc(16,16,14,0,7);x.fill();x.fillStyle="#fff";x.fillRect(9,14,14,4);x.fillRect(14,9,4,14);save("PlusDisc",c)}
 {const[c,x]=canvas(32);x.strokeStyle="#fff";x.lineWidth=3;x.beginPath();x.arc(16,16,13.5,0,7);x.stroke();save("PlusRing",c)}
 {const[c,x]=canvas(32);x.fillStyle="#12351a";x.beginPath();x.arc(16,16,14,0,7);x.fill();x.strokeStyle="#7fe06a";x.lineWidth=2.8;x.stroke();x.beginPath();x.moveTo(9.2,16.4);x.lineTo(14,21.6);x.lineTo(23.2,10.8);x.lineWidth=3.6;x.lineCap="round";x.stroke();save("CheckDisc",c)}
 document.getElementById("out").textContent="@@"+JSON.stringify(OUT)+"@@";
}catch(e){document.getElementById("out").textContent="ERROR "+e}})();
</script>
'@
$page = $page.Replace('__SRC__', ($src | ConvertTo-Json -Compress)).Replace('__NAMES__', ($names | ConvertTo-Json -Compress))
[IO.File]::WriteAllText("$sp\export.html", $page)
$edge = 'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe'
$url = 'file:///' + ("$sp\export.html" -replace '\\', '/')
$text = & $edge --headless=new --disable-gpu --virtual-time-budget=60000 "--user-data-dir=$sp\profile2" --dump-dom $url 2>$null | Out-String
$m = [regex]::Match($text, '@@(\{.*\})@@', 'Singleline')
if (-not $m.Success) { throw ('export failed: ' + $text.Substring(0, [math]::Min(400, $text.Length))) }
$data = $m.Groups[1].Value | ConvertFrom-Json
Add-Type -AssemblyName System.Drawing
$count = 0
foreach ($prop in $data.PSObject.Properties) {
    $ms = [IO.MemoryStream]::new([Convert]::FromBase64String($prop.Value))
    $bmp = [Drawing.Bitmap]::new($ms)
    $w = $bmp.Width; $h = $bmp.Height
    $lock = $bmp.LockBits([Drawing.Rectangle]::new(0, 0, $w, $h), 'ReadOnly', [Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $pixels = [byte[]]::new($w * $h * 4)
    [Runtime.InteropServices.Marshal]::Copy($lock.Scan0, $pixels, 0, $pixels.Length)   # already B,G,R,A
    $bmp.UnlockBits($lock); $bmp.Dispose()
    $head = [byte[]]::new(18)
    $head[2] = 2; $head[12] = $w -band 255; $head[13] = $w -shr 8; $head[14] = $h -band 255; $head[15] = $h -shr 8; $head[16] = 32; $head[17] = 40
    $file = [IO.File]::Create("$out\$($prop.Name).tga")
    $file.Write($head, 0, 18); $file.Write($pixels, 0, $pixels.Length); $file.Close()
    $count++
}
"$count textures, {0:n1} MB" -f ((Get-ChildItem $out -Filter *.tga | Measure-Object Length -Sum).Sum / 1MB)
