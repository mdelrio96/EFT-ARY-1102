#!/usr/bin/env python3
import argparse,json
from pathlib import Path
from urllib.parse import urlparse
p=argparse.ArgumentParser()
p.add_argument('api_url',help='URL del stage API Gateway, sin /api al final')
a=p.parse_args()
url=a.api_url.rstrip('/')
if urlparse(url).scheme!='https' or not urlparse(url).netloc or url.endswith('/api'):
    p.error('Utilice https://<api>.execute-api.<region>.amazonaws.com/<stage>')
target=Path(__file__).resolve().parents[1]/'S3Frontend/js/config.js'
target.write_text('window.CLEANMARKET_CONFIG = '+json.dumps({'apiBase':url,'serverlessEnabled':True})+';\n')
print(target)
