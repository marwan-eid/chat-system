require 'rails_helper'

RSpec.describe Chat, type: :model do
  let(:application) { FactoryBot.create(:application) }

  it 'is valid with valid attributes' do
    chat = Chat.new(application: application, number: 1)
    expect(chat).to be_valid
  end

  it 'is not valid without a number' do
    chat = Chat.new(application: application, number: nil)
    expect(chat).to_not be_valid
  end

  it 'is not valid with a duplicate number for the same application' do
    Chat.create(application: application, number: 1)
    chat = Chat.new(application: application, number: 1)
    expect(chat).to_not be_valid
  end
end
