from infra import *
import base64
base=Path(__file__).resolve().parents[2]
db=aws('rds','describe-db-instances',DBInstanceIdentifier=NAME)['DBInstances'][0]
host=db.get('Endpoint',{}).get('Address')
role='arn:aws:iam::'+s['account']+':role/LabRole'
for fn in ['procesar-carrito','crear-orden','procesar-orden']:
    if fn=='procesar-orden' and not host:print('Processor waits for RDS endpoint',flush=True);continue
    env={'TABLE_NAME':s['ddb']}
    if fn=='crear-orden':env['QUEUE_URL']=s['queue']
    extra={}
    if fn=='procesar-orden':
        env.update(DB_HOST=host,DB_USER='alumno',DB_PASS=s['db_password'],DB_NAME='cleanmarket',DB_PORT='3306')
        extra['VpcConfig']={'SubnetIds':[s['app0'],s['app1']],'SecurityGroupIds':[s['lambdasg']]}
    once('lambda_'+fn,'lambda','create-function','FunctionArn',FunctionName=NAME+'-'+fn,Runtime='nodejs22.x',Role=role,Handler='index.handler',Code={'ZipFile':base64.b64encode((base/'dist'/f'{fn}.zip').read_bytes()).decode()},Timeout=60 if fn=='procesar-orden' else 30,MemorySize=256,Environment={'Variables':env},Tags={'Project':NAME},**extra)
if 'lambda_procesar-orden' in s:
    fn=aws('lambda','get-function-configuration',FunctionName=NAME+'-procesar-orden')
    if fn.get('State')=='Active':
        arn=aws('sqs','get-queue-attributes',QueueUrl=s['queue'],AttributeNames=['QueueArn'])['Attributes']['QueueArn']
        once('sqs_mapping','lambda','create-event-source-mapping','UUID',FunctionName=NAME+'-procesar-orden',EventSourceArn=arn,BatchSize=1,Enabled=True)
print('lambda stage done',flush=True)

# V3 concurrency: bounded processing without provisioned concurrency.
for name in ['procesar-carrito','crear-orden','procesar-orden']:
    if 'lambda_'+name in s:
        aws('lambda','put-function-concurrency',FunctionName=NAME+'-'+name,ReservedConcurrentExecutions=5)
if 'sqs_mapping' in s:
    mapping=aws('lambda','get-event-source-mapping',UUID=s['sqs_mapping'])
    if mapping['State']=='Enabled' and mapping.get('ScalingConfig',{}).get('MaximumConcurrency')!=2:
        aws('lambda','update-event-source-mapping',UUID=s['sqs_mapping'],ScalingConfig={'MaximumConcurrency':2})
