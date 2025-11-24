# frozen_string_literal: true

require 'pagy'
require 'pagy/extras/array'
require 'pagy/extras/metadata'

# Pagy initializer file
# Customize only what you need and leave the rest as is
# See https://github.com/ddnexus/pagy/blob/master/lib/pagy/extras/array.rb for more options

Pagy::DEFAULT[:items] = 10
Pagy::DEFAULT[:size]  = [1,4,4,1] # nav bar links
Pagy::DEFAULT[:page_param] = :page # default param name for the page number
Pagy::DEFAULT[:params] = {} # default params for links
Pagy::DEFAULT[:link_extra] = '' # default for any tag attribute added to the pagination links
Pagy::DEFAULT[:i18n] = { :locale => 'en' } # default i18n locale.
