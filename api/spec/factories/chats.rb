FactoryBot.define do
  factory :chat do
    association :application
    sequence(:number) { |n| n }
  end
end
