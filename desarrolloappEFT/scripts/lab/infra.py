"""Isolated ET validation environment. AWS CLI uses only learner-lab."""
import json,os,subprocess,secrets,sys
from pathlib import Path
ROOT=Path(os.environ.get('ET_STATE_DIR',str(Path(__file__).resolve().parents[2]/'.lab-private'))).resolve()
ROOT.mkdir(parents=True,exist_ok=True)
ROOT.chmod(0o700)
STATE=ROOT/'aws-state.json'
s=json.loads(STATE.read_text()) if STATE.exists() else {'name':os.environ.get('ET_NAME','ary1102-et-v3'),'region':os.environ.get('AWS_REGION','us-east-1')}
NAME=s['name']
def save():
    STATE.write_text(json.dumps(s,indent=2));STATE.chmod(0o600)
def aws(service,operation,**kwargs):
    args=['aws','--profile',os.environ.get('AWS_PROFILE','learner-lab'),'--region',s['region'],service,operation,'--output','json']
    if kwargs:
        p=ROOT/'request-private.json';p.write_text(json.dumps(kwargs));p.chmod(0o600)
        args+=['--cli-input-json','file://'+str(p)]
    r=subprocess.run(args,capture_output=True,text=True)
    if r.returncode: raise RuntimeError(service+' '+operation+': '+r.stderr)
    return json.loads(r.stdout) if r.stdout.strip() else {}
def tag(resource,name):
    aws('ec2','create-tags',Resources=[resource],Tags=[{'Key':'Project','Value':NAME},{'Key':'Name','Value':name}])
def once(key,service,operation,field=None,**kw):
    if key in s:return s[key]
    r=aws(service,operation,**kw)
    for f in field.split('.') if field else []:r=r[f]
    s[key]=r;save();print(key, r if isinstance(r,str) else 'created',flush=True);return r
if __name__=='__main__':
    roles=aws('iam','list-roles')['Roles']
    cluster_role=next(r['Arn'] for r in roles if 'LabEksClusterRole' in r['RoleName'])
    node_role=next(r['Arn'] for r in roles if 'LabEksNodeRole' in r['RoleName'])
    s.update(cluster_role=cluster_role,node_role=node_role,account=aws('sts','get-caller-identity')['Account']);save()
    vpc=once('vpc','ec2','create-vpc','Vpc.VpcId',CidrBlock='10.36.0.0/22');tag(vpc,NAME)
    aws('ec2','modify-vpc-attribute',VpcId=vpc,EnableDnsSupport={'Value':True})
    aws('ec2','modify-vpc-attribute',VpcId=vpc,EnableDnsHostnames={'Value':True})
    igw=once('igw','ec2','create-internet-gateway','InternetGateway.InternetGatewayId');tag(igw,NAME+'-igw')
    if 'igw_attached' not in s:aws('ec2','attach-internet-gateway',VpcId=vpc,InternetGatewayId=igw);s['igw_attached']=True;save()
    for layer,octet in [('pub',0),('app',1),('data',2)]:
        for i,az in enumerate(['us-east-1a','us-east-1b']):
            subnet=once(f'{layer}{i}','ec2','create-subnet','Subnet.SubnetId',VpcId=vpc,CidrBlock=f'10.36.{octet}.{128*i}/25',AvailabilityZone=az)
            tag(subnet,f'{NAME}-{layer}-{i}')
            if layer=='pub':aws('ec2','create-tags',Resources=[subnet],Tags=[{'Key':'kubernetes.io/role/elb','Value':'1'}])
    pubrt=once('pubrt','ec2','create-route-table','RouteTable.RouteTableId',VpcId=vpc);tag(pubrt,NAME+'-public')
    if 'pub_routes' not in s:
        aws('ec2','create-route',RouteTableId=pubrt,DestinationCidrBlock='0.0.0.0/0',GatewayId=igw)
        for i in range(2):aws('ec2','associate-route-table',RouteTableId=pubrt,SubnetId=s[f'pub{i}'])
        s['pub_routes']=True;save()
    eip=once('eip','ec2','allocate-address','AllocationId',Domain='vpc');tag(eip,NAME+'-nat')
    nat=once('nat','ec2','create-nat-gateway','NatGateway.NatGatewayId',SubnetId=s['pub0'],AllocationId=eip);tag(nat,NAME+'-nat')
    # Create EKS while NAT initializes. No wait inside the long-running process.
    once('cluster','eks','create-cluster','cluster.name',name=NAME,version='1.35',roleArn=cluster_role,resourcesVpcConfig={'subnetIds':[s['app0'],s['app1']],'endpointPrivateAccess':True,'endpointPublicAccess':True},accessConfig={'authenticationMode':'API_AND_CONFIG_MAP','bootstrapClusterCreatorAdminPermissions':True},tags={'Project':NAME})
    for key in ['dbsg','lambdasg']:
        sg=once(key,'ec2','create-security-group','GroupId',GroupName=NAME+'-'+key,Description='ET validation '+key,VpcId=vpc);tag(sg,NAME+'-'+key)
    if 'db_lambda_rule' not in s:
        aws('ec2','authorize-security-group-ingress',GroupId=s['dbsg'],IpPermissions=[{'IpProtocol':'tcp','FromPort':3306,'ToPort':3306,'UserIdGroupPairs':[{'GroupId':s['lambdasg']}]}]);s['db_lambda_rule']=True;save()
    once('dbsubnets','rds','create-db-subnet-group','DBSubnetGroup.DBSubnetGroupName',DBSubnetGroupName=NAME,DBSubnetGroupDescription='ET private DATA',SubnetIds=[s['data0'],s['data1']],Tags=[{'Key':'Project','Value':NAME}])
    if 'db_password' not in s:s['db_password']=secrets.token_hex(16);save()
    once('rds','rds','create-db-instance','DBInstance.DBInstanceIdentifier',DBInstanceIdentifier=NAME,DBName='cleanmarket',DBInstanceClass='db.t3.micro',Engine='mysql',MasterUsername='alumno',MasterUserPassword=s['db_password'],AllocatedStorage=20,StorageType='gp2',StorageEncrypted=True,MultiAZ=True,PubliclyAccessible=False,BackupRetentionPeriod=1,DBSubnetGroupName=NAME,VpcSecurityGroupIds=[s['dbsg']],Tags=[{'Key':'Project','Value':NAME}])
    once('ddb','dynamodb','create-table','TableDescription.TableName',TableName=NAME+'-carrito',AttributeDefinitions=[{'AttributeName':k,'AttributeType':'S'} for k in ['userId','productId']],KeySchema=[{'AttributeName':'userId','KeyType':'HASH'},{'AttributeName':'productId','KeyType':'RANGE'}],BillingMode='PAY_PER_REQUEST',Tags=[{'Key':'Project','Value':NAME}])
    if 'ttl' not in s:
        try:
            active=aws('dynamodb','describe-table',TableName=s['ddb'])['Table']['TableStatus']=='ACTIVE'
        except RuntimeError as error:
            if 'ResourceNotFoundException' not in str(error):raise
            active=False
        if active:
            aws('dynamodb','update-time-to-live',TableName=s['ddb'],TimeToLiveSpecification={'Enabled':True,'AttributeName':'expiresAt'});s['ttl']=True;save()
        else:print('TTL pendiente: vuelva a ejecutar infra.py cuando DynamoDB esté ACTIVE.',flush=True)
    dlq=once('dlq','sqs','create-queue','QueueUrl',QueueName=NAME+'-dlq',tags={'Project':NAME})
    arn=aws('sqs','get-queue-attributes',QueueUrl=dlq,AttributeNames=['QueueArn'])['Attributes']['QueueArn']
    once('queue','sqs','create-queue','QueueUrl',QueueName=NAME+'-ordenes',Attributes={'VisibilityTimeout':'360','MessageRetentionPeriod':'345600','RedrivePolicy':json.dumps({'deadLetterTargetArn':arn,'maxReceiveCount':'3'})},tags={'Project':NAME})
    print('Initial provisioning submitted.',flush=True)
