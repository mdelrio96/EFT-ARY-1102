#!/usr/bin/env python3
"""Create a new REST facade. Run once per environment, after backend deployment."""
import argparse,json,subprocess,uuid

p=argparse.ArgumentParser()
p.add_argument('--alb-dns',required=True)
p.add_argument('--cart-function',required=True)
p.add_argument('--order-function',required=True)
p.add_argument('--name',default='cleanmarket-api')
p.add_argument('--region',default='us-east-1')
p.add_argument('--stage',default='prod')
a=p.parse_args()
def aws(service,op,**kw):
    cmd=['aws','--region',a.region,service,op,'--output','json']
    if kw:cmd+=['--cli-input-json',json.dumps(kw)]
    r=subprocess.run(cmd,text=True,capture_output=True)
    if r.returncode:raise RuntimeError(op+': '+r.stderr)
    return json.loads(r.stdout) if r.stdout.strip() else {}
account=aws('sts','get-caller-identity')['Account']
api=aws('apigateway','create-rest-api',name=a.name,endpointConfiguration={'types':['REGIONAL']})['id']
print('API_ID='+api,flush=True) # Retain ID even if a subsequent operation fails.
root=aws('apigateway','get-resources',restApiId=api)['items'][0]['id']
resources={'':root}
for route in ['/api','/api/products','/api/products/{id}','/api/cart','/api/cart/{productId}','/api/orders','/api/orders/{orderId}']:
    parent,part=route.rsplit('/',1)
    resources[route]=aws('apigateway','create-resource',restApiId=api,parentId=resources[parent],pathPart=part)['id']
routes=[('/api/products','GET',None),('/api/products','POST',None),('/api/products/{id}','GET',None),('/api/products/{id}','PUT',None),('/api/products/{id}','DELETE',None),('/api/cart','GET',a.cart_function),('/api/cart','POST',a.cart_function),('/api/cart/{productId}','DELETE',a.cart_function),('/api/orders','POST',a.order_function),('/api/orders/{orderId}','GET',a.order_function)]
for route,method,fn in routes:
    common=dict(restApiId=api,resourceId=resources[route],httpMethod=method)
    params={'method.request.path.id':True} if '{id}' in route else {}
    aws('apigateway','put-method',**common,authorizationType='NONE',requestParameters=params)
    if fn:
        arn=f'arn:aws:lambda:{a.region}:{account}:function:{fn}'
        aws('apigateway','put-integration',**common,type='AWS_PROXY',integrationHttpMethod='POST',uri=f'arn:aws:apigateway:{a.region}:lambda:path/2015-03-31/functions/{arn}/invocations')
    else:
        aws('apigateway','put-integration',**common,type='HTTP_PROXY',integrationHttpMethod=method,uri='http://'+a.alb_dns+route,requestParameters={'integration.request.path.id':'method.request.path.id'} if params else {})
cors={'Access-Control-Allow-Origin':"'*'",'Access-Control-Allow-Headers':"'Content-Type'",'Access-Control-Allow-Methods':"'GET,POST,PUT,DELETE,OPTIONS'"}
for route in sorted(set(r[0] for r in routes)):
    common=dict(restApiId=api,resourceId=resources[route],httpMethod='OPTIONS')
    aws('apigateway','put-method',**common,authorizationType='NONE')
    aws('apigateway','put-integration',**common,type='MOCK',requestTemplates={'application/json':'{"statusCode":200}'})
    aws('apigateway','put-method-response',**common,statusCode='200',responseParameters={'method.response.header.'+k:True for k in cors})
    aws('apigateway','put-integration-response',**common,statusCode='200',responseParameters={'method.response.header.'+k:v for k,v in cors.items()})
for kind in ['DEFAULT_4XX','DEFAULT_5XX']:
    aws('apigateway','put-gateway-response',restApiId=api,responseType=kind,responseParameters={'gatewayresponse.header.'+k:v for k,v in cors.items()})
for fn in set([a.cart_function,a.order_function]):
    aws('lambda','add-permission',FunctionName=fn,StatementId='apigw-'+uuid.uuid4().hex,Action='lambda:InvokeFunction',Principal='apigateway.amazonaws.com',SourceArn=f'arn:aws:execute-api:{a.region}:{account}:{api}/*/*/api/*')
aws('apigateway','create-deployment',restApiId=api,stageName=a.stage)
print('API_URL='+f'https://{api}.execute-api.{a.region}.amazonaws.com/{a.stage}')
