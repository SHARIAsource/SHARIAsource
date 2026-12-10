Rails.application.routes.draw do
  # For details on the DSL available within this file, see http://guides.rubyonrails.org/routing.html
  require 'sidekiq/web'

  # Staff make accounts in the admin, so there is no sign-up and no
  # account deletion. A signed-in user can still edit their own account.
  devise_for :users, skip: :registrations,
    controllers: { sessions: 'sessions' },
    path_names: { sign_in: 'login', sign_out: 'logout' }
  devise_scope :user do
    get '/users/edit', to: 'registrations#edit', as: :edit_user_registration
    match '/users', to: 'registrations#update', via: [:patch, :put], as: :user_registration
  end

  root 'home#index'
  # CloudFront's default root object turns / into /index.html.
  get '/index.html', to: 'home#index'

  # The ALB's health check. It touches the database, so a task that cannot
  # reach Postgres is replaced.
  get '/healthz', to: 'health#show'

  resource :search, only: [:show]
  resources :documents, only: [:index, :show] do
    post :secure_content
    get :secure_content
    get :download
  end
  resources :contributors, only: [:index, :show]
  resources :regions, only: [:index]
  resources :document_types, path: '/document-types', only: [:index]
  resources :collaborators, only: [:index, :show]
  resources :projects, only: [:show] do
    # The project page linked to this form in 2017. Its scripts know only
    # the query form, so old links go there.
    get ':named_filter_id', as: :search, on: :member, to: redirect { |params, _request|
      Rails.application.routes.url_helpers.project_path(params[:id], named_filter_id: [params[:named_filter_id]])
    }
  end
  resources :topics, only: [:index]
  resources :eras, only: [:index]
  resources :users, only: [:show]

  namespace :admin do
    resources :users, only: [:index, :new, :edit, :create, :update, :destroy]
    resources :projects, only: [:index, :new, :edit, :create, :update, :destroy]
    resources :named_filters, only: [:index, :new, :edit, :create, :update, :destroy]
    resources :collaborators, only: [:index, :new, :edit, :create, :update,
                                     :destroy] do
      put :sort
    end
    resources :topics, only: [:index, :new, :edit, :create, :update, :destroy] do
      put :sort
      put :sort_name, on: :collection
      put :sort_date, on: :collection
    end
    resources :themes, only: [:index, :new, :edit, :create, :update, :destroy] do
      put :sort
      put :sort_name, on: :collection
      put :sort_date, on: :collection
    end
    resources :document_types, path: '/document-types', only: [
      :index, :new, :edit, :create, :update, :destroy
    ] do
      put :sort
      put :sort_name, on: :collection
    end
    resources :reference_types, path: '/reference-types', only: [
      :index, :new, :edit, :create, :update, :destroy
    ] do
      put :sort
      put :sort_name, on: :collection
      put :sort_date, on: :collection
    end
    resources :languages, only: [:index, :new, :edit, :create, :update, :destroy] do
      put :sort
      put :sort_name, on: :collection
    end
    resources :regions, only: [:index, :new, :edit, :create, :update, :destroy] do
      put :sort
      put :sort_name, on: :collection
      put :sort_date, on: :collection
    end
    resources :tags, only: [:index, :new, :edit, :create, :update, :destroy] do
      put :sort
      put :sort_name, on: :collection
      put :sort_date, on: :collection
    end
    resources :eras, only: [:index, :new, :edit, :create, :update, :destroy] do
      put :sort
      put :sort_name, on: :collection
    end
    resources :miscs, only: [:index, :new, :edit, :create, :update, :destroy] do
      put :sort
    end
    resources :documents, only: [:new, :edit, :create, :update, :destroy] do
      collection do
        get 'published'
        get 'unpublished'
      end
    end

    resources :attached_files, only: [:index, :create]
  end

  authenticate :user, lambda {|u| u.is_editor? } do
    mount Sidekiq::Web => '/sidekiq'
  end

  get '*slug', controller: 'misc', action: 'show'
  get "/web/viewer", :to => redirect('/web/viewer.html')
end
