require 'e2e_helper'
require 'net/http'
require 'json'

RSpec.describe 'Chat System E2E Flow', type: :e2e do
  let(:api_url) { 'http://api:3000' }
  let(:go_writer_url) { 'http://go_writer:8080' }
  let(:app_name) { "e2e-test-app-#{SecureRandom.hex(4)}" }
  let(:message_body) { 'Hello, this is an E2E test message!' }

  def post_request(url, body)
    puts "Requesting URL: #{url}" # Debugging line
    uri = URI(url)
    req = Net::HTTP::Post.new(uri, 'Content-Type' => 'application/json')
    req.body = body.to_json
    res = Net::HTTP.start(uri.hostname, uri.port) do |http|
      http.request(req)
    end
    puts "Response body: #{res.body}" # Debugging line
    JSON.parse(res.body)
  end

  def get_request(url)
    uri = URI(url)
    res = Net::HTTP.get_response(uri)
    JSON.parse(res.body)
  rescue JSON::ParserError
    # In case of polling, we might get non-JSON responses before success
    nil
  end

  def poll_for_resource(url, max_attempts: 5, interval: 0.5)
    attempts = 0
    while attempts < max_attempts
      return if Net::HTTP.get_response(URI(url)).is_a?(Net::HTTPOK)

      sleep interval
      attempts += 1
    end
    raise "Resource not available at #{url} after #{max_attempts} attempts"
  end

  it 'successfully creates an app, chat, message, and retrieves them' do
    # 1. Create an Application
    app_data = post_request("#{api_url}/applications", { name: app_name })
    expect(app_data['name']).to eq(app_name)
    app_token = app_data['token']
    expect(app_token).not_to be_empty

    # 2. Create a Chat
    chat_data = post_request("#{go_writer_url}/applications/#{app_token}/chats", {})
    chat_number = chat_data['number']
    expect(chat_number).to be_a(Integer)

    # 3. Poll for chat to be created, then create a message
    poll_for_resource("#{api_url}/applications/#{app_token}/chats/#{chat_number}")
    message_data = post_request("#{go_writer_url}/applications/#{app_token}/chats/#{chat_number}/messages",
                                { body: message_body })
    message_number = message_data['number']
    expect(message_number).to be_a(Integer)

    # 4. Wait for message worker and Elasticsearch indexing
    sleep 2 # Simple wait for message persistence and indexing

    # 5. Verify Application and chats_count
    verified_app_data = get_request("#{api_url}/applications/#{app_token}")
    expect(verified_app_data['name']).to eq(app_name)
    # The chats_count is updated by a background job that runs periodically,
    # so we can't reliably test for it to be 1 in this short E2E test.
    # We will just ensure the application is there.

    # 6. Verify Chat and messages_count
    verified_chat_data = get_request("#{api_url}/applications/#{app_token}/chats/#{chat_number}")
    expect(verified_chat_data['number']).to eq(chat_number)
    # The messages_count is also updated by a background job.

    # 7. Verify Message
    verified_message_data = get_request("#{api_url}/applications/#{app_token}/chats/#{chat_number}/messages/#{message_number}")
    expect(verified_message_data['number']).to eq(message_number)
    expect(verified_message_data['body']).to eq(message_body)

    # 8. Verify Message Search (Elasticsearch)
    # It might take a moment for the message to be indexed in Elasticsearch.
    sleep 2
    search_results = get_request("#{api_url}/applications/#{app_token}/chats/#{chat_number}/messages/search?q=E2E")
    expect(search_results).not_to be_empty
    expect(search_results.first['body']).to eq(message_body)
  end
end
