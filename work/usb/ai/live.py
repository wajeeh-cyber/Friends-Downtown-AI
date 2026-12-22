from pathlib import Path
import os,sys,runpy,io,json,subprocess,urllib.request,traceback
from http.server import ThreadingHTTPServer,BaseHTTPRequestHandler
from PIL import Image,ImageOps
import numpy as np,onnxruntime as ort
base=Path(__file__).resolve().parent
os.chdir(base)
meta=json.loads(Path("Phase9/labels.json").read_text())
data=json.loads(Path("Phase6/ingredients.json").read_text())
chat=runpy.run_path("Phase9/friends_chat.py")["load"](base/"Phase9")
net=ort.InferenceSession("Friends14.onnx",providers=["CPUExecutionProvider"])
def predict(b):
 with Image.open(io.BytesIO(b),formats=["JPEG","PNG","WEBP"]) as im:
  if im.width*im.height>12000000:raise ValueError()
  x=np.asarray(ImageOps.exif_transpose(im).convert("RGB").resize((160,160),Image.Resampling.BILINEAR))/255.
 x=((x-meta["mean"])/meta["std"]).transpose(2,0,1)[None].astype("float32")
 y=net.run(None,{"photo":x})[0][0]
 s=np.exp(y-y.max());s/=s.sum()
 i,j,k=s.argsort()[-3:][::-1]
 unsure=bool(s[i]<.60 or s[i]-s[j]<.15)
 key=meta["classes"][i]
 return dict(candidates=[dict(label=meta["classes"][n],score=round(float(s[n]),5)) for n in [i,j,k]],needs_confirmation=unsure,profile=None if unsure else dict(label=key,notice=data["notice"],**data["dishes"][key]),notice=data["notice"])
class Handler(BaseHTTPRequestHandler):
 def do_POST(self):
  try:
   n=int(self.headers.get("Content-Length",0))
   if not 0<n<=6291456:return self.send_error(413)
   b=self.rfile.read(n)
   if self.path=="/chat":
    with urllib.request.urlopen(menu_url,timeout=5) as r:result={"answer":chat(json.loads(b)["message"],json.load(r))}
   elif self.path=="/predict-food":result=predict(b)
   else:return self.send_error(404)
   out=json.dumps(result).encode()
   self.send_response(200);self.send_header("Content-Type","application/json");self.send_header("Content-Length",str(len(out)));self.end_headers();self.wfile.write(out)
  except Exception:
   traceback.print_exc();self.send_error(422)
import threading
srv=ThreadingHTTPServer(("127.0.0.1",0),Handler)
proc=subprocess.Popen(["node","live.mjs"],cwd=base.parent,env=dict(os.environ,FRIENDS_AI_PORT=str(srv.server_port)),stdout=subprocess.PIPE,text=True)
try:
 line=proc.stdout.readline().strip()
 if not line.isdigit() or proc.poll() is not None:raise RuntimeError("Node startup failed")
 port=int(line)
 menu_url=f"http://127.0.0.1:{port}/api/menu"
 threading.Thread(target=srv.serve_forever,daemon=True).start()
 with urllib.request.urlopen(menu_url,timeout=6) as r:
  assert isinstance(json.load(r)["products"],list)
 print("Laptop backend OK",port,flush=True)
 if "--local-only" not in sys.argv:
  adb=Path.home()/"AppData/Local/Android/Sdk/platform-tools/adb.exe"
  def run(*args):
   return subprocess.check_output([adb,*args],timeout=20,text=True).strip()
  try:
   devices=run("devices","-l")
   target=next((s.split()[0] for s in devices.splitlines() if "model:TECNO_CN5c" in s and " device " in s),None)
   if not target:raise RuntimeError("Reconnect TECNO wireless debugging")
   run("-s",target,"reverse","tcp:8787",f"tcp:{port}")
   result=run("-s",target,"shell",r"""printf 'GET /api/menu HTTP/1.0\r\nHost: localhost\r\n\r\n' | timeout 8 toybox nc -q 5 127.0.0.1 8787 | head -c 32""")
   print("PHONE CONNECTED" if "200 OK" in result else "Phone connection not verified",flush=True)
  except (OSError,RuntimeError,subprocess.SubprocessError) as ex:print("Phone check failed",ex)
  print("Keep this window open. Ctrl+C to stop.")
  proc.wait()
  raise RuntimeError("Node stopped")
except KeyboardInterrupt:pass
finally:
 srv.server_close()
 if proc.poll() is None:proc.terminate()
 proc.wait()
