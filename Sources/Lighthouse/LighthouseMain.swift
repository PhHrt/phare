import LighthouseKit
import PhareUI

/// Point d'entrée de l'édition Lighthouse : l'app de Phare, avec les pages et la palette de Lighthouse.
@main
struct LighthouseMain {
    @MainActor
    static func main() {
        PhareHost.configuration = LighthouseEdition.configuration()
        PhareApp.main()
    }
}
