chef_gem 'aws-sdk-s3' do
  action :install
end

aws_config = node['nginx']['aws_s3']
region = aws_config['region'].to_s
bucket = aws_config['bucket'].to_s
object_key = aws_config['object_key'].to_s

ruby_block 'authenticate to Amazon S3 with access keys' do
  block do
    require 'aws-sdk-s3'

    client = Aws::S3::Client.new(
      region: region,
      access_key_id: ENV.fetch('AWS_ACCESS_KEY_ID'),
      secret_access_key: ENV.fetch('AWS_SECRET_ACCESS_KEY')
    )
    response = client.head_object(bucket: bucket, key: object_key)
    Chef::Log.info("Authenticated S3 HeadObject request succeeded; content length: #{response.content_length}")
  end
  sensitive true
end
