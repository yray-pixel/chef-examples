default['nginx']['ssl']['certificate_path'] = '/etc/ssl/certs'
default['nginx']['ssl']['private_key_path'] = '/etc/ssl/private'

default['nginx']['hashicorp_vault']['enabled'] = true
default['nginx']['hashicorp_vault']['url'] = 'https://vault.example.com:8200'
default['nginx']['hashicorp_vault']['kv_api_version'] = 2
default['nginx']['hashicorp_vault']['mount'] = 'applications'
default['nginx']['hashicorp_vault']['path'] = 'nginx/tls'
default['nginx']['hashicorp_vault']['key'] = 'passphrase'
default['nginx']['hashicorp_vault']['password_file'] = '/etc/nginx/secrets/tls_passphrase'

default['nginx']['aws_s3']['enabled'] = true
default['nginx']['aws_s3']['region'] = 'us-east-1'
default['nginx']['aws_s3']['bucket'] = 'example-bucket'
default['nginx']['aws_s3']['object_key'] = 'examples/status.txt'

default['security']['fail2ban']['enabled'] = true
default['security']['ufw']['enabled'] = true
default['security']['ssh']['disable_root'] = true
default['security']['ssh']['password_auth'] = false