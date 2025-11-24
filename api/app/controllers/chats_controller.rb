require 'net/http'
require 'json'

class ChatsController < ApplicationController
  include ChatFinder
  include Pagy::Frontend

  def index
    app = Application.includes(:chats).find_by!(token: params[:token])
    @pagy, @chats = pagy(app.chats.select(:number, :messages_count).order(:number), items: params[:items])
    render json: {
      chats: @chats,
      pagy: {
        page: @pagy.page,
        items: @pagy.items,
        count: @pagy.count,
        pages: @pagy.pages,
        next: @pagy.next,
        prev: @pagy.prev
      }
    }
  end

  def show
    chat = Rails.cache.fetch("chat_#{params[:token]}_#{params[:number]}", expires_in: 1.hour) do
      find_chat!
    end
    render json: { number: chat.number, messages_count: chat.messages_count }
  end

  def create
    go_writer_url = ENV.fetch('GO_WRITER_URL', 'http://go_writer:8080')
    uri = URI(go_writer_url)
    uri.path = "/applications/#{params[:token]}/chats"

    http = Net::HTTP.new(uri.host, uri.port)
    request = Net::HTTP::Post.new(uri.request_uri, { 'Content-Type' => 'application/json' })

    response = http.request(request)

    if response.code == '202'
      render json: JSON.parse(response.body), status: :accepted
    else
      render json: { error: response.body }, status: response.code.to_i
    end
  end
end
