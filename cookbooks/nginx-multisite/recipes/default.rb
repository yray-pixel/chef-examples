include_recipe 'nginx-multisite::security'
include_recipe 'nginx-multisite::nginx'
include_recipe 'nginx-multisite::ssl'
include_recipe 'nginx-multisite::sites'

if node['nginx']['hashicorp_vault']['enabled']
  include_recipe 'nginx-multisite::ssl_hashicorp'
end

if node['nginx']['aws_s3']['enabled']
  include_recipe 'nginx-multisite::aws_artifact'
end
