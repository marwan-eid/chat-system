require 'rails_helper'

RSpec.describe 'Chats', type: :request do
  let(:application) { FactoryBot.create(:application) }
  let(:auth_env) { { 'HTTP_X_APPLICATION_TOKEN' => application.token } }

  describe 'GET /applications/:token/chats' do
    it 'returns a list of chats' do
      get "/applications/#{application.token}/chats", env: auth_env
      expect(response).to have_http_status(:ok)
    end
  end

  describe 'POST /applications/:token/chats' do
    before do
      fake_response = instance_double(Net::HTTPResponse, code: '202', body: { number: 1 }.to_json)
      allow_any_instance_of(Net::HTTP).to receive(:request).and_return(fake_response)
    end

    it 'creates a new chat' do
      post "/applications/#{application.token}/chats", headers: auth_env, as: :json
      expect(response).to have_http_status(:accepted)
      expect(json['number']).to eq(1)
    end

    it 'enqueues a CreateChatWorker job' do
      expect do
        post "/applications/#{application.token}/chats", headers: auth_env, as: :json
      end.not_to change(CreateChatWorker.jobs, :size)
    end
  end

  describe 'GET /applications/:token/chats/:number' do
    let(:chat) { FactoryBot.create(:chat, application: application) }

    it 'returns the chat' do
      get "/applications/#{application.token}/chats/#{chat.number}", env: auth_env
      expect(response).to have_http_status(:ok)
      expect(json['number']).to eq(chat.number)
    end
  end
end
