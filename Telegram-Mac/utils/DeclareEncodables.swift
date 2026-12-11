import Postbox
import TelegramMediaResources

private var telegramUIDeclaredEncodables: Void = {
    registerTelegramMediaResources()
}()

public func telegramUIDeclareEncodables() {
    let _ = telegramUIDeclaredEncodables
}
