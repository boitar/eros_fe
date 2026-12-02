#include <Velopack.hpp>

#include <filesystem>
#include <fstream>
#include <iostream>
#include <stdexcept>
#include <string>

int main(int argc, char** argv) {
  if (argc != 3) {
    std::cerr << "Usage: velopack_upgrade_smoke <portable-root> <release-dir>\n";
    return 2;
  }

  const std::filesystem::path app_root(argv[1]);
  const std::filesystem::path release_dir(argv[2]);
  Velopack::VelopackLocatorConfig locator{
      app_root.string(),
      (app_root / "Update.exe").string(),
      (app_root / "packages").string(),
      (app_root / "current" / "sq.version").string(),
      (app_root / "current").string(),
      true};

  Velopack::UpdateManager manager(
      std::make_unique<Velopack::FileSource>(release_dir.string()), nullptr,
      &locator);
  std::cerr << "Checking the local update feed\n";
  auto update = manager.CheckForUpdates();
  if (!update) {
    std::cerr << "No newer Velopack package is present in the test feed\n";
    return 3;
  }

  const auto package_path = release_dir / update->TargetFullRelease.FileName;
  const auto backup_path = package_path.string() + ".test-backup";
  std::filesystem::copy_file(
      package_path, backup_path,
      std::filesystem::copy_options::overwrite_existing);

  bool checksum_rejected = false;
  {
    std::fstream package(package_path,
                         std::ios::in | std::ios::out | std::ios::binary);
    char first_byte = 0;
    package.read(&first_byte, 1);
    first_byte ^= 0x01;
    package.seekp(0);
    package.write(&first_byte, 1);
  }
  try {
    std::cerr << "Checking rejection of a corrupted package\n";
    manager.DownloadUpdates(*update);
  } catch (const std::exception&) {
    checksum_rejected = true;
  }
  std::filesystem::copy_file(
      backup_path, package_path,
      std::filesystem::copy_options::overwrite_existing);
  std::filesystem::remove(backup_path);
  if (!checksum_rejected) {
    std::cerr << "Velopack accepted a package with a broken checksum\n";
    return 4;
  }

  std::cerr << "Retrying with the restored package\n";
  manager.DownloadUpdates(*update);
  std::cerr << "Scheduling the staged update\n";
  manager.WaitExitThenApplyUpdates(*update, false, false);
  return 0;
}
