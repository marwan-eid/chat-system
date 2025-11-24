class Message < ApplicationRecord
  include Elasticsearch::Model
  include Elasticsearch::Model::Callbacks

  belongs_to :chat

  validates :number, presence: true
  validates :number, uniqueness: { scope: :chat_id }
  validates :body, presence: true

  settings index: { number_of_shards: 1 } do
    mappings dynamic: false do
      indexes :body, type: :text
      indexes :chat_id, type: :keyword
    end
  end

  def as_indexed_json(_options = {})
    { body: body, chat_id: chat_id }
  end
end
