Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  # The public site is the home page plus the legal pages. HTML only, so
  # /privacy.html is not a second address for /privacy.
  scope module: :public, format: false do
    root "pages#home"
    get ":slug", to: "pages#show", constraints: { slug: /privacy|terms/ }, as: :public_page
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
  resources :invitations, param: :token, only: %i[ show update ]

  # Every signed-in user's own profile, password and sessions.
  resource :account, only: %i[ show update ]
  namespace :account do
    resource :password, only: :update
    resources :sessions, only: %i[ index destroy ]
  end

  # Administrator sign-in codes (ADR-010).
  namespace :mfa do
    resource :challenge, only: %i[ show update ]
    resource :code, only: :create
  end

  namespace :admin do
    root "dashboards#show"

    resources :staff_members, path: "staff", only: %i[ index new create edit update ] do
      scope module: :staff_members do
        resource :deactivation, only: %i[ create destroy ]
        resource :invitation, only: :create
      end
    end

    resource :settings, only: %i[ show update ]
  end

  namespace :client, path: "portal" do
    root "dashboards#show"
  end
end
