module Bridgekit
  # Opens a link to a file (a PDF invoice, a ticket, a spreadsheet) in the
  # system's viewer, with its share button, instead of the web view, which
  # can't save or share it. Contract: docs/components/preview.md.
  #
  #   <%= link_to "Invoice", invoice_path(@invoice, format: :pdf), data: Bridgekit::Preview.data %>
  #   <%= link_to "Ticket", ticket_path(@ticket, format: :pdf), data: Bridgekit::Preview.data(filename: "ticket-#{@ticket.number}.pdf") %>
  #
  # The app downloads the file with the web view's own session (cookies), so
  # a signed-in download works. filename: names the file in the viewer and
  # when shared; else the server's Content-Disposition, else the URL's. In
  # browsers the link is a plain link.
  module Preview
    CONTROLLER = "bridgekit--preview"

    def self.data(filename: nil, data: nil)
      DataAttributes.merge(data, controller: CONTROLLER, action: "#{CONTROLLER}#open", filename:)
    end
  end
end
