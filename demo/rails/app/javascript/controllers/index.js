import { application } from "controllers/application"
import { eagerLoadControllersFrom } from "@hotwired/stimulus-loading"
import { registerBridgekit } from "bridgekit"

eagerLoadControllersFrom("controllers", application)
registerBridgekit(application)
