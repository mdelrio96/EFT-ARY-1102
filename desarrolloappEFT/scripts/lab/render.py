#!/usr/bin/env python3
from infra import *
import base64
base=Path(__file__).resolve().parents[2]
db=aws('rds','describe-db-instances',DBInstanceIdentifier=NAME)['DBInstances'][0]
if db['DBInstanceStatus']!='available':raise SystemExit('RDS aún no está available')
out=ROOT/'k8s';out.mkdir(exist_ok=True)
host=db['Endpoint']['Address']
for p in (base/'k8s').glob('*.yaml'):
    if p.name=='secret.yaml':continue
    text=p.read_text().replace('<ACCOUNT_ID>',s['account']).replace('us-east-1.amazonaws.com',s['region']+'.amazonaws.com').replace('<RDS_ENDPOINT>',host)
    (out/p.name).write_text(text)
secret={'apiVersion':'v1','kind':'Secret','metadata':{'name':'cleanmarket-secret','namespace':'cleanmarket'},'type':'Opaque','stringData':{'DB_USER':'alumno','DB_PASS':s['db_password']}}
q=out/'secret.json';q.write_text(json.dumps(secret));q.chmod(0o600)
print('Manifiestos privados:',out)
