Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  scope module: :public do
    root "pages#home"
  end

  controller :sessions do
    get "login" => :new, as: :login
    post "login" => :create
    delete "logout" => :destroy, as: :logout
  end

  controller :passwords do
    get "forgot-password" => :new, as: :forgot_password
    post "forgot-password" => :create
  end

  resources :passwords, path: "reset-password", param: :token, only: %i[ edit update ]

  namespace :admin do
    root "dashboards#show"
  end

  namespace :client, path: "portal" do
    root "dashboards#show"
  end

  # Layout previews and the component styleguide for development and test only;
  # never drawn in production.
  if Rails.env.local?
    namespace :dev do
      get "layouts/:layout", to: "layout_previews#show", as: :layout_preview
    end

    namespace :admin do
      resource :styleguide, only: %i[ show update ]
    end
  end
end
