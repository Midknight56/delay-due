import SwiftUI

struct HomeScreen: View {
  let workspace: Workspace

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: T.gap) {
        Text(workspace.name).font(T.title).foregroundStyle(T.p.text).accessibilityAddTraits(.isHeader)
        Text(S.t("home.placeholder")).font(T.body).foregroundStyle(T.p.secondText)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(T.edge)
    }
  }
}
