Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  # Public pages are HTML only, so /about.html is not a second address for /about.
  scope module: :public, format: false do
    root "pages#home"
    resources :services, only: %i[ index show ], param: :slug
    get ":slug", to: "pages#show", constraints: { slug: /about|process|pricing|contact|privacy|terms/ }, as: :public_page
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

    resources :media_assets, only: %i[ index new create edit update destroy ]
    resources :pages, only: %i[ index edit update ] do
      resource :publication, only: %i[ create destroy ], module: :pages
      resources :sections, controller: "page_sections", only: %i[ new create edit update destroy ] do
        scope module: :page_sections do
          resource :publication, only: %i[ create destroy ]
          resource :position, only: :update
        end
      end
    end
    resources :services, only: %i[ index new create edit update destroy ] do
      scope module: :services do
        resource :publication, only: %i[ create destroy ]
        resource :position, only: :update
      end
    end
    resources :faqs, only: %i[ index new create edit update destroy ] do
      scope module: :faqs do
        resource :publication, only: %i[ create destroy ]
        resource :position, only: :update
      end
    end
    resources :navigation_links, only: %i[ index new create edit update destroy ] do
      scope module: :navigation_links do
        resource :publication, only: %i[ create destroy ]
        resource :position, only: :update
      end
    end
    resource :settings, only: %i[ show update ]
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
