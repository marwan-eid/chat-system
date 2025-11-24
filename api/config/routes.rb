Rails.application.routes.draw do
  require 'sidekiq/web'
  mount Sidekiq::Web => '/sidekiq'

  get '/health', to: ->(env) { [200, {}, ['OK']] }

  scope :applications do
    post '/', to: 'applications#create'
    get '/', to: 'applications#index'
    get '/:token', to: 'applications#show'
    put '/:token', to: 'applications#update'
    patch '/:token', to: 'applications#update'
    scope '/:token/chats' do
      post '/', to: 'chats#create'
      get '/', to: 'chats#index'
      get '/:number', to: 'chats#show'
      scope '/:number/messages' do
        post '/', to: 'messages#create'
        get '/', to: 'messages#index'
        get '/search', to: 'messages#search'
        get '/:message_number', to: 'messages#show'
        put '/:message_number', to: 'messages#update'
        patch '/:message_number', to: 'messages#update'
      end
    end
  end
end
