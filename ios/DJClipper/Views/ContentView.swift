import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = ClipFormViewModel()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("SoundCloud URL")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        TextField("https://soundcloud.com/...", text: $viewModel.url)
                            .textContentType(.URL)
                            .keyboardType(.URL)
                            .autocapitalization(.none)
                            .autocorrectionDisabled()
                    }
                }

                Section {
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Start Time")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            TextField("45:30", text: $viewModel.startTime)
                                .keyboardType(.numbersAndPunctuation)
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Text("End Time")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            TextField("52:15", text: $viewModel.endTime)
                                .keyboardType(.numbersAndPunctuation)
                        }
                    }
                }

                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Clip Name")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        TextField("That insane drop", text: $viewModel.clipName)
                    }
                }

                Section {
                    Button(action: viewModel.queueClip) {
                        HStack {
                            Spacer()
                            if viewModel.isSubmitting {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle())
                            } else {
                                Text("Queue Clip")
                                    .fontWeight(.semibold)
                            }
                            Spacer()
                        }
                    }
                    .disabled(!viewModel.isValid || viewModel.isSubmitting)
                }

                if viewModel.pendingCount > 0 {
                    Section {
                        HStack {
                            Image(systemName: "clock")
                                .foregroundColor(.orange)
                            Text("\(viewModel.pendingCount) clip\(viewModel.pendingCount == 1 ? "" : "s") pending")
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("DJ Clipper")
            .onAppear {
                viewModel.checkClipboard()
                viewModel.updatePendingCount()
            }
            .alert("Error", isPresented: $viewModel.showError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(viewModel.errorMessage)
            }
            .alert("Success", isPresented: $viewModel.showSuccess) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Clip queued! It will be processed when you open your Mac.")
            }
        }
    }
}

#Preview {
    ContentView()
}
