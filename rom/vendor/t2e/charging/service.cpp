/*
 * SPDX-License-Identifier: MIT
 *
 * Stops and resumes charging for LineageOS' charging control. LineageOS decides when;
 * this only writes the switch of MediaTek's charger driver (mtk_charger_framework).
 */
#define LOG_TAG "t2e-chargingd"

#include <aidl/vendor/lineage/health/BnChargingControl.h>
#include <aidl/vendor/lineage/health/ChargingControlSupportedMode.h>
#include <android-base/file.h>
#include <android-base/logging.h>
#include <android-base/unique_fd.h>
#include <android/binder_manager.h>
#include <android/binder_process.h>

#include <cerrno>
#include <cstdio>
#include <string>

#include <fcntl.h>

using ::aidl::vendor::lineage::health::BnChargingControl;
using ::aidl::vendor::lineage::health::ChargingControlSupportedMode;
using ::aidl::vendor::lineage::health::ChargingLimitInfo;
using ::ndk::ScopedAStatus;

namespace {

// Two numbers: the first lifts the current limits and stays 0, 1 as the second stops
// charging. Unlike /sys/charger_sys/charger_sys, which stock uses, this leaves the input
// on, so the phone runs from USB power.
constexpr char kSwitch[] = "/proc/mtk_battery_cmd/current_cmd";

ScopedAStatus unsupported() {
    return ScopedAStatus::fromExceptionCode(EX_UNSUPPORTED_OPERATION);
}

class ChargingControl : public BnChargingControl {
  public:
    ScopedAStatus getChargingEnabled(bool* enabled) override {
        std::string text;
        int stopped;
        if (!android::base::ReadFileToString(kSwitch, &text) ||
            sscanf(text.c_str(), "%*d %d", &stopped) != 1) {
            PLOG(ERROR) << "Cannot read " << kSwitch;
            return ScopedAStatus::fromExceptionCode(EX_ILLEGAL_STATE);
        }
        *enabled = stopped == 0;
        return ScopedAStatus::ok();
    }

    ScopedAStatus setChargingEnabled(bool enabled) override {
        // Resuming turns the charger on before the driver's next temperature check, so
        // only write a change.
        bool current;
        if (getChargingEnabled(&current).isOk() && current == enabled) return ScopedAStatus::ok();

        android::base::unique_fd fd(open(kSwitch, O_WRONLY | O_CLOEXEC));
        if (!fd.ok() || !android::base::WriteStringToFd(enabled ? "0 0" : "0 1", fd)) {
            int error = errno;
            PLOG(ERROR) << "Cannot write " << kSwitch;
            return ScopedAStatus::fromServiceSpecificError(error);
        }
        LOG(INFO) << (enabled ? "Charging resumed" : "Charging stopped");
        return ScopedAStatus::ok();
    }

    ScopedAStatus getSupportedMode(int32_t* mode) override {
        // LineageOS does not expect 0, whatever the state of the switch.
        *mode = static_cast<int32_t>(ChargingControlSupportedMode::TOGGLE) |
                static_cast<int32_t>(ChargingControlSupportedMode::BYPASS);
        return ScopedAStatus::ok();
    }

    ScopedAStatus getChargingDeadline(int64_t*) override { return unsupported(); }
    ScopedAStatus setChargingDeadline(int64_t) override { return unsupported(); }
    ScopedAStatus getChargingLimit(ChargingLimitInfo*) override { return unsupported(); }
    ScopedAStatus setChargingLimit(const ChargingLimitInfo&) override { return unsupported(); }
};

}  // namespace

int main() {
    ABinderProcess_setThreadPoolMaxThreadCount(0);
    auto service = ndk::SharedRefBase::make<ChargingControl>();
    const std::string name = std::string(ChargingControl::descriptor) + "/default";
    // Register first: the system server waits for the service.
    if (AServiceManager_addService(service->asBinder().get(), name.c_str()) != STATUS_OK) {
        LOG(ERROR) << "Cannot register " << name;
        return EXIT_FAILURE;
    }
    // Resume if an earlier instance died while charging was stopped.
    service->setChargingEnabled(true);
    ABinderProcess_joinThreadPool();
    return EXIT_FAILURE;
}
