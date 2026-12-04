import Foundation
import WidgetEngineXPC

func installWidgetEngineService() {
    let serviceName = WidgetEngineXPC.embeddedServiceName() ?? "com.kidzyaka.taugram.WidgetService"
    WidgetEngineXPC.install(serviceName: serviceName)
}
