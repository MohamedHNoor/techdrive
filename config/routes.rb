Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  # Development email inbox (letter_opener_web). The gem is development-only, so never mounted elsewhere.
  mount LetterOpenerWeb::Engine, at: "/letter_opener" if Rails.env.development?

  # The public site is the home page, the enquiry form and the legal pages.
  # HTML only, so /privacy.html is not a second address for /privacy. The
  # sitemap and robots.txt answer at their one fixed path, with the format set
  # by the route.
  scope module: :public, format: false do
    root "pages#home"
    get "contact", to: "enquiries#new", as: :contact
    post "contact", to: "enquiries#create"
    get "contact/thanks", to: "enquiries#thanks", as: :contact_thanks
    get "sitemap.xml", to: "sitemaps#show", as: :sitemap, defaults: { format: "xml" }
    get "robots.txt", to: "robots#show", as: :robots, defaults: { format: "text" }
    get ":slug", to: "pages#show", constraints: { slug: /privacy|terms|cookies/ }, as: :public_page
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
  # A proposal recipient's signed review link (OD-06), authorized by the token, not a sign-in.
  # The recipient accepts or rejects there (22c); the decision page then confirms it once.
  resources :proposal_reviews, param: :token, only: :show do
    resource :decision, only: %i[ show create ], controller: "proposal_decisions"
  end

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
    resources :enquiries, only: %i[ index show ]
    # Before resources :leads, so /admin/leads/pipeline is never read as a lead id.
    namespace :leads do
      resource :pipeline, only: :show
    end
    resources :leads, only: %i[ index show ] do
      scope module: :leads do
        resources :activities, only: :create
        resource :stage, only: :update
        resource :loss, only: %i[ new create ]
        resource :archive, only: %i[ create destroy ]
        resource :assignment, only: :update
        resource :conversion, only: %i[ new create ]
        resources :proposals, only: %i[ new create ]
        resources :follow_ups, path: "follow-ups", only: :create do
          scope module: :follow_ups do
            resource :completion, only: :create
          end
        end
      end
    end
    resources :follow_ups, path: "follow-ups", only: :index
    resources :proposals, only: %i[ index show edit update ] do
      scope module: :proposals do
        resource :pdf, only: :show
        resource :issue, only: %i[ new create ]
        resource :revision, only: :create
      end
    end
    resources :email_deliveries, path: "email-deliveries", only: :index
    resources :notifications, only: :index do
      member { patch :read }
      collection { patch :read_all }
    end

    resources :client_organizations, path: "clients", only: %i[ index new create show edit update ] do
      scope module: :client_organizations do
        resource :archive, only: %i[ create destroy ]
        resources :proposals, only: %i[ index new create ]
        resources :contacts, only: %i[ index new create edit update ] do
          scope module: :contacts do
            resource :invitation, only: :create
            resource :deactivation, only: %i[ create destroy ]
          end
        end
      end
    end
  end

  namespace :client, path: "portal" do
    root "dashboards#show"
  end
end
