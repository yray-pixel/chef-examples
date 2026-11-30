require 'json'
require 'net/http'
require 'uri'

config = node['nginx']['hashicorp_vault']
raise 'Vault KV API version must be 2' unless config['kv_api_version'].to_i == 2

secret_file = config['password_file']

directory ::File.dirname(secret_file) do
  owner 'root'
  group 'root'
  mode '0700'
  recursive true
end

file secret_file do
  content lazy {
    url = "#{config['url'].chomp('/')}/v1/#{config['mount']}/data/#{config['path']}"
    response = Net::HTTP.get_response(URI(url), 'X-Vault-Token' => ENV.fetch('VAULT_TOKEN'))
    response.value
    value = JSON.parse(response.body).dig('data', 'data', config['key'])
    raise 'Vault value must be a string' unless value.is_a?(String)
    value
  }
  owner 'root'
  group 'root'
  mode '0600'
  sensitive true
end
