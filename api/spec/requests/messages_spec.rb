require 'rails_helper'

RSpec.describe 'Messages', type: :request do
  let(:application) { FactoryBot.create(:application) }
  let(:chat) { FactoryBot.create(:chat, application: application) }
  let(:auth_env) { { 'HTTP_X_APPLICATION_TOKEN' => application.token } }

  describe 'GET /applications/:token/chats/:number/messages' do
    it 'returns a list of messages' do
      get "/applications/#{application.token}/chats/#{chat.number}/messages", env: auth_env
      expect(response).to have_http_status(:ok)
    end
  end

  describe 'POST /applications/:token/chats/:number/messages' do
    before do
      fake_response = instance_double(Net::HTTPResponse, code: '202', body: { number: 1 }.to_json)
      allow_any_instance_of(Net::HTTP).to receive(:request).and_return(fake_response)
    end

    it 'creates a new message' do
      post "/applications/#{application.token}/chats/#{chat.number}/messages", params: { body: 'Test Message' },
                                                                               headers: auth_env, as: :json
      expect(response).to have_http_status(:accepted)
      expect(json['number']).to eq(1)
    end

    it 'enqueues a CreateMessageWorker job' do
      expect do
        post "/applications/#{application.token}/chats/#{chat.number}/messages", params: { body: 'Test Message' },
                                                                                 headers: auth_env, as: :json
      end.not_to change(CreateMessageWorker.jobs, :size)
    end
  end

  describe 'GET /applications/:token/chats/:number/messages/:message_number' do
    let(:message) { FactoryBot.create(:message, chat: chat) }

    it 'returns the message' do
      get "/applications/#{application.token}/chats/#{chat.number}/messages/#{message.number}", env: auth_env
      expect(response).to have_http_status(:ok)
      expect(json['number']).to eq(message.number)
      expect(json['body']).to eq(message.body)
    end
  end

  describe 'PUT /applications/:token/chats/:number/messages/:message_number' do
    let(:message) { FactoryBot.create(:message, chat: chat) }

    it 'updates the message' do
      put "/applications/#{application.token}/chats/#{chat.number}/messages/#{message.number}",
          params: { body: 'New Body' }, env: auth_env
      expect(response).to have_http_status(:ok)
      expect(json['body']).to eq('New Body')
    end
  end

  describe 'GET /applications/:token/chats/:number/messages/search' do
    let!(:message1) { FactoryBot.create(:message, chat: chat, body: 'hello world') }
    let!(:message2) { FactoryBot.create(:message, chat: chat, body: 'another message') }

    it 'returns the search results' do
      Message.__elasticsearch__.refresh_index!
      get "/applications/#{application.token}/chats/#{chat.number}/messages/search?q=hello", env: auth_env
      expect(response).to have_http_status(:ok)
      expect(json.length).to eq(1)
      expect(json[0]['body']).to eq('hello world')
    end
  end
end
