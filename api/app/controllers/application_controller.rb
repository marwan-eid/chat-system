class ApplicationController < ActionController::API
  include Pagy::Backend
  include ChatFinder
  include Pagy::Frontend
  include ActionController::Rendering
  include ActionController::Helpers

  rescue_from ActiveRecord::RecordNotFound do
    render json: { error: 'Record not found' }, status: :not_found
  end

  rescue_from ActiveRecord::RecordInvalid do
    render json: { error: 'Record invalid' }, status: :unprocessable_entity
  end

  rescue_from ActiveRecord::RecordNotUnique do
    render json: { error: 'Record already exists' }, status: :unprocessable_entity
  end
end
