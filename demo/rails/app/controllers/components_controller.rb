class ComponentsController < ApplicationController
  before_action :set_component

  def show
    if @component.available?
      render @component.slug
    else
      render :coming
    end
  end

  def next
  end

  private
    def set_component
      @component = DemoComponent.find(params[:id])
    end
end
