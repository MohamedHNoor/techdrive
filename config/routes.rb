Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  root "pages#home"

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
