require 'net/http'
require 'json'

class MessagesController < ApplicationController
  include ChatFinder
  include Pagy::Frontend

  def index
    chat = find_chat!
    @pagy, @messages = pagy(chat.messages.select(:number, :body).order(:number), items: params[:items])
    render json: {
      messages: @messages,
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
    chat = find_chat!
    msg = chat.messages.find_by!(number: params[:message_number])
    render json: { number: msg.number, body: msg.body }
  end

  def create
    go_writer_url = ENV.fetch('GO_WRITER_URL', 'http://go_writer:8080')
    uri = URI(go_writer_url)
    uri.path = "/applications/#{params[:token]}/chats/#{params[:number]}/messages"

    http = Net::HTTP.new(uri.host, uri.port)
    request = Net::HTTP::Post.new(uri.request_uri, { 'Content-Type' => 'application/json' })
    request.body = { body: params.require(:body) }.to_json

    response = http.request(request)

    if response.code == '202'
      render json: JSON.parse(response.body), status: :accepted
    else
      render json: { error: response.body }, status: response.code.to_i
    end
  end

  def update
    chat = find_chat!
    msg = chat.messages.find_by!(number: params[:message_number])

    body_param = params.require(:body).to_s.strip
    if body_param.empty?
      render json: { error: 'Message body cannot be empty' }, status: :unprocessable_entity
      return
    end

    msg.update!(body: body_param)
    render json: { number: msg.number, body: msg.body }
  rescue ActionController::ParameterMissing => e
    render json: { error: e.message }, status: :bad_request
  end

  def search
    chat = find_chat!
    q = params[:q].to_s
    return render json: { results: [] } if q.strip.empty?

    begin
      results = Message.search({
                                 query: {
                                   bool: {
                                     must: { match: { body: q } },
                                     filter: { term: { chat_id: chat.id } }
                                   }
                                 }
                               }).records
      render json: results.map { |m| { number: m.number, body: m.body } }
    rescue Elasticsearch::Transport::Transport::Errors::ServiceUnavailable => e
      Rails.logger.error("Elasticsearch search failed: #{e.message}")
      render json: { error: 'Search service is currently unavailable. Please try again later.' },
             status: :service_unavailable
    rescue StandardError => e
      Rails.logger.error("An unexpected error occurred during search: #{e.message}")
      render json: { error: 'An unexpected error occurred during search.' }, status: :internal_server_error
    end
  end
end
