"""Generate the campaign's specimen with the reading shown by the demo garage."""
from pathlib import Path
import base64, json, sys
from datetime import date

root=Path(__file__).resolve().parents[3]
sys.path.insert(0,str(root/'marketing/demo'))
from extras import invoice

service=json.load(sys.stdin)
pdf=invoice(service['bike'],date.fromisoformat(service['date']),service['km'],service['note'],service['cents'])
print(base64.b64encode(pdf).decode('ascii'))
