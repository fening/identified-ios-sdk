#if os(iOS)
import IdentifiedCore
import SwiftUI

/// `IdDetails.tsx`: first "Provide an ID" (issuing country and ID type), then
/// the details for that ID. iOS keeps the native date picker, as the web does on iOS.
struct IDDetailsView: View {
    @Environment(\.verificationCopy) private var copy
    @EnvironmentObject private var flow: FlowModel
    @Environment(\.theme) private var theme
    @Environment(\.locale) private var locale
    @State private var dob: Date?
    @State private var idType: String?
    @State private var idNumber = ""
    @State private var passportIssuer: String?
    @State private var busy = false
    @State private var error: String?
    @State private var loaded = false
    @State private var showsDatePicker = false
    @State private var selectedDate = Date()

    @State private var countryCode = IDCountries.defaultCode
    @State private var showsDetails = false
    @State private var showsCountryPicker = false

    var body: some View {
        let options = IDDetailsInput.options(allowed: flow.session?.allowedIdTypes ?? [], requiredChecks: flow.session?.requiredChecks ?? [])
        let issuers = IDDetailsInput.passportIssuerOptions(session: flow.session, idType: idType)
        let country = IDCountries.country(countryCode)
        let isNationalID = idType == IDDetailsInput.nationalID
        let isGhanaCard = isNationalID && country.code == IDCountries.defaultCode
        FlowScaffold(title: showsDetails ? copy.string("id.title") : copy.string("id.choose.title"),
                     subtitle: showsDetails ? copy.string("id.subtitle") : copy.string("id.choose.subtitle"),
                     step: .idDetails, showsFooter: showsDetails,
                     onBack: showsDetails && options.count > 1 ? { if !busy { showsDetails = false; error = nil } } : nil) {
            if showsDetails {
                VStack(alignment: .leading, spacing: 16) {
                    if !issuers.isEmpty { issuerField(issuers) }
                    FieldBox(label: copy.string("id.dob")) {
                        Button {
                            selectedDate = dob ?? defaultDate
                            showsDatePicker = true
                        } label: {
                            closedTrigger(value: dob.map { $0.formatted(.dateTime.year().month(.abbreviated).day().locale(locale)) }, symbol: "calendar")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(copy.string("id.dob"))
                        .accessibilityValue(dob.map { $0.formatted(date: .long, time: .omitted) } ?? "")
                    }
                    FieldBox(label: isNationalID ? country.numberLabel(language: copy.language) : copy.string("id.number"), isFilled: !idNumber.isEmpty) {
                        TextField("", text: $idNumber)
                            .textInputAutocapitalization(isGhanaCard ? .characters : .never)
                            .keyboardType(isNationalID && country.nationalID.pattern?.hasPrefix("^\\d") == true ? .numberPad : .default)
                            .autocorrectionDisabled()
                    }
                    if isNationalID {
                        BodyText(country.hint(language: copy.language), secondary: true, size: 13).padding(.top, -8)
                    }
                    if let error { ErrorText(message: error) }
                }
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    if !options.isEmpty { countryField(country) }
                    VStack(spacing: 2) {
                        ForEach(options, id: \.key) { option in
                            typeRow(option.key, country: country)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: theme.radius * 2, style: .continuous))
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(copy.string("id.type"))
                    if options.isEmpty { ErrorText(message: copy.string("id.unavailable")) }
                }
            }
        } footer: {
            PrimaryButton(
                title: flow.canPhotographAfterIDDetails ? copy.string("brief.take_id_photo") : copy.string("flow.continue"),
                busyTitle: copy.string("flow.saving"), busy: busy,
                enabled: !options.isEmpty && !idNumber.trimmingCharacters(in: .whitespaces).isEmpty
            ) {
                Task { await save() }
            }
        }
        .onAppear { prefill(options) }
        .sheet(isPresented: $showsDatePicker) { datePickerSheet }
        .sheet(isPresented: $showsCountryPicker) {
            CountryPickerSheet(selected: countryCode) { code in
                showsCountryPicker = false
                guard code != countryCode else { return }
                countryCode = code
                if idType == IDDetailsInput.nationalID { idNumber = "" }
                error = nil
            }
            .environment(\.theme, theme)
            .environment(\.verificationCopy, copy)
        }
    }

    /// "Issuing country": an outlined field that opens a searchable list.
    private func countryField(_ country: IDCountry) -> some View {
        FieldBox(label: copy.string("id.country")) {
            Button { showsCountryPicker = true } label: {
                closedTrigger(value: country.name(language: copy.language), symbol: "chevron.down")
            }
            .buttonStyle(.plain)
            .disabled(busy)
            .accessibilityLabel(copy.string("id.country"))
            .accessibilityValue(country.name(language: copy.language))
        }
    }

    /// One ID type: a tonal row that moves on to the details when tapped.
    private func typeRow(_ key: String, country: IDCountry) -> some View {
        let selected = idType == key
        let title = key == IDDetailsInput.nationalID ? country.nationalIDLabel(language: copy.language) : copy.idType(key)
        let detail: String = key == IDDetailsInput.nationalID && country.nationalID.registry != nil
            ? copy.format("id.recommended", country.nationalID.registry ?? "")
            : copy.idTypeDetail(key)
        return Button {
            selectType(key)
            showsDetails = true
        } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title).font(theme.body(16, weight: .medium)).foregroundStyle(theme.palette.textPrimary)
                    Text(verbatim: detail).font(theme.body(13)).foregroundStyle(theme.palette.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 15, weight: .regular))
                    .foregroundStyle(theme.palette.textSecondary).accessibilityHidden(true)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(minHeight: 64)
            .background(selected ? theme.accentSoft : theme.cardSurface)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func selectType(_ type: String) {
        guard idType != type else { return }
        idType = type
        idNumber = ""
        passportIssuer = nil
        error = nil
    }

    private func issuerField(_ issuers: [String]) -> some View {
        let other = IDDetailsInput.otherPassportIssuer
        let options = issuers.filter { $0 != other }
            .map { (code: $0, label: IDDetailsInput.passportIssuerName($0, locale: locale)) }
            .sorted { $0.label.compare($1.label, locale: locale) == .orderedAscending }
            + [(code: other, label: copy.string("id.passport_issuer_other"))]
        let selected = options.first { $0.code == passportIssuer }
        let title = copy.string("id.passport_issuer")
        return FieldBox(label: title, isFilled: selected != nil) {
            Menu {
                ForEach(options, id: \.code) { option in
                    Button {
                        passportIssuer = option.code
                        error = nil
                    } label: {
                        if selected?.code == option.code {
                            Label(option.label, systemImage: "checkmark")
                        } else {
                            Text(option.label)
                        }
                    }
                }
            } label: {
                closedTrigger(value: selected?.label, symbol: "chevron.down")
            }
            .accessibilityLabel(title)
            .accessibilityValue(selected?.label ?? "")
            .disabled(busy)
        }
    }

    private func closedTrigger(value: String?, symbol: String) -> some View {
        HStack(spacing: 12) {
            Text(value ?? " ").font(theme.body(18)).foregroundStyle(theme.palette.textPrimary)
            Spacer(minLength: 0)
            Image(systemName: symbol).font(.system(size: 18, weight: .regular))
                .foregroundStyle(theme.palette.textSecondary).accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
        // Expand the hit surface to include the FieldBox's interior padding.
        .padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 8)
        .contentShape(Rectangle())
        .padding(.horizontal, -16).padding(.top, -24).padding(.bottom, -8)
    }

    private var datePickerSheet: some View {
        NavigationStack {
            ScrollView {
                DatePicker(copy.string("id.dob"), selection: $selectedDate,
                           in: earliest...Date(), displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .padding(20)
            }
            .background(theme.palette.background.ignoresSafeArea())
            .navigationTitle(copy.string("id.dob"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(copy.string("flow.done")) {
                        dob = selectedDate
                        showsDatePicker = false
                    }
                    .foregroundStyle(theme.palette.accent)
                }
            }
        }
        .environment(\.theme, theme)
        .tint(theme.palette.accent)
    }

    /// The web opens its picker 25 years back and allows 120.
    private var defaultDate: Date { Calendar.current.date(byAdding: .year, value: -25, to: Date()) ?? Date() }
    private var earliest: Date { Calendar.current.date(byAdding: .year, value: -120, to: Date()) ?? .distantPast }

    private func prefill(_ options: [IDTypeOption]) {
        guard !loaded else { return }
        loaded = true
        let details = flow.session?.idDetails
        dob = details?.dob.flatMap(IDDetailsInput.date(fromDOB:))
        idType = details?.idType.flatMap { saved in options.contains { $0.key == saved } ? saved : nil }
        if options.count == 1 { idType = options[0].key }
        idNumber = details?.idNumber ?? ""
        countryCode = IDCountries.country(details?.idCountry).code
        // Back from the documents with everything saved, or a single choice:
        // open on the details rather than the choice.
        showsDetails = options.count == 1 || (idType != nil && dob != nil && !idNumber.isEmpty)
        let issuers = IDDetailsInput.passportIssuerOptions(session: flow.session, idType: idType)
        passportIssuer = details?.passportIssuer.flatMap { issuers.contains($0) ? $0 : nil }
    }

    private func save() async {
        error = nil
        let country = IDCountries.country(countryCode)
        switch IDDetailsInput.validate(dob: dob, idType: idType, idNumber: idNumber, country: country.code) {
        case .missingDateOfBirth:
            error = copy.string("id.missing_dob")
            return
        case .missingType:
            error = copy.string("id.missing_type")
            return
        case .invalidGhanaCard:
            error = copy.string("id.invalid_ghana")
            return
        case .invalidNationalNumber:
            error = copy.format("id.invalid_number", country.numberLabel(language: copy.language), country.hint(language: copy.language))
            return
        case nil:
            break
        }
        guard let dob, let idType else { return }
        busy = true
        defer { busy = false }
        do {
            try await flow.saveIDDetails(dob: IDDetailsInput.dobString(dob), idType: idType,
                                         idNumber: idNumber.trimmingCharacters(in: .whitespacesAndNewlines),
                                         passportIssuer: passportIssuer, idCountry: country.code)
        } catch {
            self.error = flow.message(for: error) ?? copy.string("id.error")
        }
    }
}

/// The searchable list of the 54 issuing countries.
private struct CountryPickerSheet: View {
    let selected: String
    let pick: (String) -> Void
    @Environment(\.verificationCopy) private var copy
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        let countries = IDCountries.sorted(language: copy.language).filter {
            query.isEmpty || $0.name(language: copy.language).localizedCaseInsensitiveContains(query) || $0.code.caseInsensitiveCompare(query) == .orderedSame
        }
        NavigationStack {
            List {
                ForEach(countries, id: \.code) { country in
                    Button { pick(country.code) } label: {
                        HStack {
                            Text(verbatim: country.name(language: copy.language)).font(theme.body(16)).foregroundStyle(theme.palette.textPrimary)
                            Spacer(minLength: 0)
                            if country.code == selected {
                                Image(systemName: "checkmark").foregroundStyle(theme.palette.accent).accessibilityHidden(true)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(country.code == selected ? .isSelected : [])
                }
                if countries.isEmpty {
                    Text(copy.string("id.country.none")).font(theme.body(15)).foregroundStyle(theme.palette.textSecondary)
                }
            }
            .listStyle(.plain)
            .searchable(text: $query, prompt: copy.string("id.country.search"))
            .navigationTitle(copy.string("id.country"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(copy.string("flow.done")) { dismiss() }.foregroundStyle(theme.palette.accent)
                }
            }
        }
        .tint(theme.palette.accent)
    }
}
#endif
