require 'rails_helper'

RSpec.describe 'Applications', type: :request do
  let(:application) { FactoryBot.create(:application) }
  let(:auth_env) { { 'HTTP_X_APPLICATION_TOKEN' => application.token } }

  describe 'GET /applications' do
    it 'returns a list of applications' do
      get '/applications', env: auth_env
      expect(response).to have_http_status(:ok)
    end
  end

  describe 'POST /applications' do
    it 'creates a new application' do
      post '/applications', params: { name: 'Test App' }
      expect(response).to have_http_status(:created)
      expect(json['name']).to eq('Test App')
      expect(json['token']).to be_a(String)
    end
  end

  describe 'GET /applications/:token' do
    it 'returns the application' do
      get "/applications/#{application.token}", env: auth_env
      expect(response).to have_http_status(:ok)
      expect(json['name']).to eq(application.name)
      expect(json['token']).to eq(application.token)
    end
  end

  describe 'PUT /applications/:token' do
    it 'updates the application' do
      put "/applications/#{application.token}", params: { name: 'New Name' }, env: auth_env
      expect(response).to have_http_status(:ok)
      expect(json['name']).to eq('New Name')
    end
  end
end
