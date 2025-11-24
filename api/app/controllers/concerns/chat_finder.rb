module ChatFinder
  extend ActiveSupport::Concern

  private

  def find_chat!
    app = Application.find_by!(token: params[:token])
    app.chats.find_by!(number: params[:number])
  end
end
