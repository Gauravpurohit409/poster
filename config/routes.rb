Rails.application.routes.draw do
  devise_for :users, controllers: { registrations: "users/registrations" }

  root "pages#home"
  get "privacy", to: "pages#privacy"
  get "terms", to: "pages#terms"
  get "inbox", to: "inbox#index", as: :inbox
  post "inbox/reply", to: "inbox#reply", as: :inbox_reply
  post "inbox/demo_lead", to: "inbox#demo_lead", as: :inbox_demo_lead
  get "manage", to: "manage#show", as: :manage
  patch "manage/opt_settings", to: "manage#update_opt_settings", as: :manage_opt_settings
  post "manage/tags", to: "manage#create_tag", as: :manage_tags
  patch "manage/tags/:id", to: "manage#update_tag", as: :manage_tag
  delete "manage/tags/:id", to: "manage#destroy_tag"
  post "manage/lists", to: "manage#create_list", as: :manage_lists
  patch "manage/lists/:id", to: "manage#update_list", as: :manage_list
  delete "manage/lists/:id", to: "manage#destroy_list"
  post "manage/attributes", to: "manage#create_attribute", as: :manage_attributes
  patch "manage/attributes/:id", to: "manage#update_attribute", as: :manage_attribute
  patch "manage/attributes/:id/move", to: "manage#move_attribute", as: :move_manage_attribute
  delete "manage/attributes/:id", to: "manage#destroy_attribute"
  post "manage/invites", to: "manage#invite", as: :manage_invites
  patch "manage/members/:id", to: "manage#update_member", as: :manage_member
  delete "manage/members/:id", to: "manage#remove_member"
  get "projects", to: "projects#index", as: :projects
  post "projects", to: "projects#create"
  post "projects/:id/switch", to: "projects#switch", as: :switch_project
  delete "projects/:id", to: "projects#destroy", as: :project
  get "invites/:token", to: "invites#show", as: :invite
  post "invites/:token", to: "invites#accept"
  resources :contacts, only: %i[index new create show edit update] do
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

  resource :ads_connection, only: %i[show create update destroy], path: "ads/connection" do
    post :check
  end
  resources :ads, only: %i[index new create show destroy] do
    get :cities, on: :collection
    member do
      post :publish
      post :pause
      post :resume
      post :refresh
    end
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
    post "deauthorize", to: "deauthorize#create"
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
