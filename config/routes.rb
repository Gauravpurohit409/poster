Rails.application.routes.draw do
  devise_for :users, controllers: { registrations: "users/registrations" }

  root "pages#home"
  get "privacy", to: "pages#privacy"
  get "terms", to: "pages#terms"
  get "inbox", to: "inbox#index", as: :inbox
  resources :contacts, only: %i[index new create] do
    collection do
      get :import
      post :import, action: :create_import
      get :export
      post :bulk
      post :broadcast
    end
  end
  resources :contact_lists, only: %i[create update] do
    member do
      post :import
    end
  end
  get "data_deletion/:code", to: "data_deletion#show", as: :data_deletion_status
  get "dashboard", to: "dashboard#show", as: :dashboard

  resources :templates do
    member do
      post :submit
      post :duplicate
    end
  end

  resources :campaigns, only: %i[index new create show edit update destroy] do
    collection do
      get :sample
      post :audience_preview
      post :download_invalid
    end
    member do
      post :launch
      post :cancel
      get :invalid_numbers
      get :export
    end
  end

  resource :whatsapp_profile, only: %i[show update], path: "whatsapp/profile", controller: "whatsapp_profiles" do
    post :picture
    patch :display_name
    patch :username
    delete :username, action: :destroy_username
    post :official_business_account
  end

  resource :settings, only: %i[show update] do
    get :embedded_signup, to: redirect("/settings")
    post :embedded_signup, action: :connect
    delete :embedded_signup, action: :disconnect
  end

  namespace :webhooks do
    get "meta", to: "meta#verify", as: :meta
    post "meta", to: "meta#receive"
    post "data_deletion", to: "data_deletion#create"
    get "data_deletion/:code", to: "/data_deletion#show", as: :data_deletion_status
  end

  get "up" => "rails/health#show", as: :rails_health_check

  if Rails.env.development?
    require "sidekiq/web"
    authenticate :user do
      mount Sidekiq::Web => "/sidekiq"
    end
  end
end
