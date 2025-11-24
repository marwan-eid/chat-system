require 'rails_helper'

RSpec.describe 'Database Optimization', type: :model do
  it 'uses an index for finding an application by token' do
    application = FactoryBot.create(:application)

    # Using EXPLAIN, we can see the query plan.
    # In this case, it should show that it's using the index on the `token` column.
    query = "EXPLAIN SELECT * FROM applications WHERE token = '#{application.token}'"
    result = ActiveRecord::Base.connection.execute(query)

    puts 'Query plan for finding an application by token:'
    result.each do |row|
      puts row
    end

    # We expect to see something like "Using index" or "index scan" in the output.
    # The exact output will vary depending on the database (MySQL, PostgreSQL, etc.).
    # For MySQL, we'd look for "idx_on_applications_token" or similar in the "key" column.
    expect(result.to_a.to_s).to include('index')
  end

  it 'uses an index for finding an application by name' do
    # Use a unique name to avoid collisions with other tests.
    unique_name = "test_app_#{SecureRandom.hex(4)}"
    FactoryBot.create(:application, name: unique_name)

    # Using EXPLAIN on a query that filters by the indexed 'name' column.
    query = "EXPLAIN SELECT * FROM applications WHERE name = '#{unique_name}'"
    result = ActiveRecord::Base.connection.execute(query)

    puts "\nQuery plan for finding an application by name:"
    result.each do |row|
      puts row
    end

    # We expect to see that an index is used because the 'name' column has a unique index.
    expect(result.to_a.to_s).to include('index')
  end
end
