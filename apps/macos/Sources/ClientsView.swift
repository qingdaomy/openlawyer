import SwiftUI
import OpenLawyerCore

struct ClientsView: View {
    @EnvironmentObject var app: AppState
    @State private var query = ""

    private var filtered: [Contact] {
        guard !query.isEmpty else { return app.contacts }
        return app.contacts.filter {
            $0.name.localizedCaseInsensitiveContains(query)
            || $0.company.localizedCaseInsensitiveContains(query)
            || $0.tags.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    // 从工作台底部“全部客户”跳转时，显式把客户页滚回顶部，
                    // 避免沿用工作台滚动位置导致标题和新增按钮被顶出视野。
                    Color.clear
                        .frame(height: 0)
                        .id("clientsTop")

                    VStack(alignment: .leading, spacing: 16) {
                        PageHeader(
                            title: "客户",
                            subtitle: "共享时间线 · 标签复用 · 扫码来源可追溯"
                        ) {
                            Button {
                                app.showAddContact = true
                            } label: {
                                Image(systemName: "plus")
                                    .scaledFont(size: 12, weight: .semibold)
                            }
                            .buttonStyle(GhostButtonStyle())
                            .help("新增客户")
                        }

                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .scaledFont(size: 11)
                                .foregroundStyle(Theme.muted)
                            TextField("搜索姓名、公司、标签", text: $query)
                                .textFieldStyle(.plain)
                                .scaledFont(size: 12)
                                .foregroundStyle(Theme.text)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Theme.panel))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.border, lineWidth: 1))

                        if filtered.isEmpty {
                            EmptyHint(symbol: "person.crop.circle.badge.questionmark",
                                      title: "还没有客户",
                                      detail: "手动新增，或等客户扫码后自动进入")
                        } else {
                            VStack(spacing: 8) {
                                ForEach(filtered) { contact in
                                    contactRow(contact)
                                }
                            }
                        }
                    }
                    .padding(24)
                }
            }
            .onAppear {
                resetScrollToTop(proxy)
            }
        }
    }

    private func resetScrollToTop(_ proxy: ScrollViewProxy) {
        DispatchQueue.main.async {
            proxy.scrollTo("clientsTop", anchor: .top)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            proxy.scrollTo("clientsTop", anchor: .top)
        }
    }

    private func contactRow(_ contact: Contact) -> some View {
        let selected = app.selectedContactID == contact.id
        return Button {
            app.selectedContactID = contact.id
        } label: {
            HStack(spacing: 12) {
                Text(String(contact.name.prefix(1)))
                    .scaledFont(size: 13, weight: .semibold)
                    .foregroundStyle(Theme.accent)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Theme.accentSoft))

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 7) {
                        Text(contact.name)
                            .scaledFont(size: 13, weight: .medium)
                            .foregroundStyle(Theme.text)
                        Text(contact.type)
                            .scaledMono(9)
                            .foregroundStyle(Theme.muted)
                    }
                    Text(contact.displayCompany)
                        .scaledFont(size: 11)
                        .foregroundStyle(Theme.secondary)
                }

                Spacer(minLength: 8)

                HStack(spacing: 5) {
                    ForEach(tags(of: contact).prefix(3), id: \.self) { tag in
                        TagChip(text: tag, tint: Theme.accent)
                    }
                }

                Text(contact.source)
                    .scaledMono(9)
                    .foregroundStyle(Theme.muted)
                    .frame(width: 84, alignment: .trailing)

                Image(systemName: "chevron.right")
                    .scaledFont(size: 9, weight: .semibold)
                    .foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? Theme.panelAlt : Theme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(selected ? Theme.accent.opacity(0.35) : Theme.border, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func tags(of contact: Contact) -> [String] {
        contact.tags.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
    }
}
