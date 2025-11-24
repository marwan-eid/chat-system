require 'rails_helper'

RSpec.describe Message, type: :model do
  let(:application) { FactoryBot.create(:application) }
  let(:chat) { FactoryBot.create(:chat, application: application) }

  it 'is valid with valid attributes' do
    message = Message.new(chat: chat, number: 1, body: 'Test Message')
    expect(message).to be_valid
  end

  it 'is not valid without a number' do
    message = Message.new(chat: chat, number: nil, body: 'Test Message')
    expect(message).to_not be_valid
  end

  it 'is not valid without a body' do
    message = Message.new(chat: chat, number: 1, body: nil)
    expect(message).to_not be_valid
  end

  it 'is not valid with a duplicate number for the same chat' do
    Message.create(chat: chat, number: 1, body: 'Test Message')
    message = Message.new(chat: chat, number: 1, body: 'Another Message')
    expect(message).to_not be_valid
  end
end
