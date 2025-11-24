class ApplicationsController < ApplicationController
  include Pagy::Frontend

  def index
    @pagy, @apps = pagy(Application.select(:name, :token, :chats_count).order(:id), items: params[:items])
    render json: {
      applications: @apps.map { |app| { name: app.name, token: app.token, chats_count: app.chats_count } },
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
    app = Application.find_by!(token: params[:token])
    render json: { name: app.name, token: app.token, chats_count: app.chats_count }
  end

  def create
    app = Application.create!(name: params.require(:name))
    render json: { name: app.name, token: app.token }, status: :created
  end

  def update
    app = Application.find_by!(token: params[:token])
    app.update!(name: params.require(:name))
    render json: { name: app.name, token: app.token }
  end
end
