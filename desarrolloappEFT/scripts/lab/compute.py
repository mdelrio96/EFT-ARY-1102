from infra import *
nat=aws('ec2','describe-nat-gateways',NatGatewayIds=[s['nat']])['NatGateways'][0]
if nat['State']=='available' and 'app_routes' not in s:
    for layer in ['app','data']:
        rt=once(layer+'rt','ec2','create-route-table','RouteTable.RouteTableId',VpcId=s['vpc']);tag(rt,NAME+'-'+layer)
        if layer=='app':aws('ec2','create-route',RouteTableId=rt,DestinationCidrBlock='0.0.0.0/0',NatGatewayId=s['nat'])
        for i in range(2):aws('ec2','associate-route-table',RouteTableId=rt,SubnetId=s[f'{layer}{i}'])
    once('ddb_endpoint','ec2','create-vpc-endpoint','VpcEndpoint.VpcEndpointId',VpcId=s['vpc'],ServiceName='com.amazonaws.us-east-1.dynamodb',VpcEndpointType='Gateway',RouteTableIds=[s['apprt']])
    s['app_routes']=True;save()
cluster=aws('eks','describe-cluster',name=NAME)['cluster']
print('cluster',cluster['status'],flush=True)
if cluster['status']=='ACTIVE':
    s['ekssg']=cluster['resourcesVpcConfig']['clusterSecurityGroupId'];save()
    if 'db_eks_rule' not in s:
        aws('ec2','authorize-security-group-ingress',GroupId=s['dbsg'],IpPermissions=[{'IpProtocol':'tcp','FromPort':3306,'ToPort':3306,'UserIdGroupPairs':[{'GroupId':s['ekssg']}]}]);s['db_eks_rule']=True;save()
    once('lt','ec2','create-launch-template','LaunchTemplate.LaunchTemplateId',LaunchTemplateName=NAME,LaunchTemplateData={'BlockDeviceMappings':[{'DeviceName':'/dev/xvda','Ebs':{'VolumeSize':20,'VolumeType':'gp3','Encrypted':True,'DeleteOnTermination':True}}]})
    once('nodes','eks','create-nodegroup','nodegroup.nodegroupName',clusterName=NAME,nodegroupName=NAME,nodeRole=s['node_role'],subnets=[s['app0'],s['app1']],instanceTypes=['t3.medium'],amiType='AL2023_x86_64_STANDARD',scalingConfig={'minSize':2,'maxSize':4,'desiredSize':2},launchTemplate={'id':s['lt'],'version':'1'},tags={'Project':NAME})
    once('auto_mode','eks','update-cluster-config','update.id',name=NAME,computeConfig={'enabled':True,'nodePools':[]},kubernetesNetworkConfig={'elasticLoadBalancing':{'enabled':True}},storageConfig={'blockStorage':{'enabled':True}})
    versions=aws('eks','describe-addon-versions',addonName='metrics-server',kubernetesVersion=cluster['version'])['addons'][0]['addonVersions']
    version=next((v['addonVersion'] for v in versions if any(c.get('defaultVersion') for c in v['compatibilities'])),versions[0]['addonVersion'])
    once('metrics','eks','create-addon','addon.addonName',clusterName=NAME,addonName='metrics-server',addonVersion=version)
    aws('eks','update-kubeconfig',name=NAME,kubeconfig=str(ROOT/'kubeconfig'),alias=NAME) if False else None
print('rds',aws('rds','describe-db-instances',DBInstanceIdentifier=NAME)['DBInstances'][0]['DBInstanceStatus'],flush=True)
