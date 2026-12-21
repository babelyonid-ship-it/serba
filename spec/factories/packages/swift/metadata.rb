# frozen_string_literal: true

FactoryBot.define do
  factory :swift_package_metadatum, class: 'Packages::Swift::Metadatum' do
    package { association(:swift_package) }
    project { package.project }
    identifier { package.name&.downcase }
    version { package.version }
  end
end
