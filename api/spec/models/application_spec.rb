require 'rails_helper'

RSpec.describe Application, type: :model do
  it 'is valid with valid attributes' do
    app = Application.new(name: 'Test App')
    expect(app).to be_valid
  end

  it 'is not valid without a name' do
    app = Application.new(name: nil)
    expect(app).to_not be_valid
  end

  it 'generates a token on creation' do
    app = Application.create(name: 'Test App')
    expect(app.token).to_not be_nil
  end
end
