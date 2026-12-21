# frozen_string_literal: true

get :work_items, to: 'work_items#calendar', constraints: ->(req) { req.format == :ics }
get :work_items, to: 'work_items#rss', constraints: ->(req) { req.format == :atom }

resources :saved_views, only: [:show], path: 'work_items/views'

resources :work_items, only: [:index, :new, :show, :edit], param: :iid, constraints: { iid: /\d+/ } do
  collection do
    post :import_csv
    post 'import_csv/authorize', to: 'work_items#authorize'
  end

  member do
    get '/designs(/*vueroute)', to: 'work_items#show', as: :designs, format: false
  end
end
