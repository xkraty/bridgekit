class HomeController < ApplicationController
  def index
    @groups = DemoComponent.by_group
  end
end
