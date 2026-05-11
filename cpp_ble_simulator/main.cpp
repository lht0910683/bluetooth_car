#include <iostream>
#include <string>

#include <winrt/Windows.Devices.Bluetooth.h>
#include <winrt/Windows.Devices.Bluetooth.GenericAttributeProfile.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Storage.Streams.h>

using namespace winrt;
using namespace Windows::Devices::Bluetooth;
using namespace Windows::Devices::Bluetooth::GenericAttributeProfile;
using namespace Windows::Foundation;
using namespace Windows::Storage::Streams;

static constexpr wchar_t kServiceUuid[] = L"0000ffe0-0000-1000-8000-00805f9b34fb";
static constexpr wchar_t kCharacteristicUuid[] = L"0000ffe1-0000-1000-8000-00805f9b34fb";

std::string ReadUtf8(IBuffer const& buffer)
{
    DataReader reader = DataReader::FromBuffer(buffer);
    std::string value(reader.UnconsumedBufferLength(), '\0');
    if (!value.empty())
    {
        reader.ReadBytes(array_view<uint8_t>(
            reinterpret_cast<uint8_t*>(value.data()),
            reinterpret_cast<uint8_t*>(value.data() + value.size())));
    }
    return value;
}

void PrintCommand(std::string const& command)
{
    std::cout << "收到手机指令: " << command << std::endl;

    if (command == "F")
        std::cout << "执行: 前进" << std::endl;
    else if (command == "B")
        std::cout << "执行: 后退" << std::endl;
    else if (command == "L")
        std::cout << "执行: 左转" << std::endl;
    else if (command == "R")
        std::cout << "执行: 右转" << std::endl;
    else if (command == "S")
        std::cout << "执行: 停止" << std::endl;
    else
        std::cout << "执行: 未知指令" << std::endl;
}

fire_and_forget OnReadRequested(
    GattLocalCharacteristic const&,
    GattReadRequestedEventArgs const& args)
{
    auto deferral = args.GetDeferral();

    try
    {
        GattReadRequest request = co_await args.GetRequestAsync();
        if (request)
        {
            DataWriter writer;
            writer.WriteString(L"Windows BLE Car Simulator");
            request.RespondWithValue(writer.DetachBuffer());
        }
    }
    catch (hresult_error const& e)
    {
        std::wcerr << L"读取请求处理失败: " << e.message().c_str() << std::endl;
    }

    deferral.Complete();
}

fire_and_forget OnWriteRequested(
    GattLocalCharacteristic const&,
    GattWriteRequestedEventArgs const& args)
{
    auto deferral = args.GetDeferral();

    try
    {
        GattWriteRequest request = co_await args.GetRequestAsync();
        if (request)
        {
            PrintCommand(ReadUtf8(request.Value()));

            if (request.Option() == GattWriteOption::WriteWithResponse)
            {
                request.Respond();
            }
        }
    }
    catch (hresult_error const& e)
    {
        std::wcerr << L"写入请求处理失败: " << e.message().c_str() << std::endl;
    }

    deferral.Complete();
}

IAsyncAction RunAsync()
{
    auto serviceUuid = guid(kServiceUuid);
    auto characteristicUuid = guid(kCharacteristicUuid);

    GattServiceProviderResult providerResult =
        co_await GattServiceProvider::CreateAsync(serviceUuid);

    if (providerResult.Error() != BluetoothError::Success)
    {
        std::cout << "创建 BLE 服务失败，错误码: "
                  << static_cast<int>(providerResult.Error()) << std::endl;
        co_return;
    }

    GattServiceProvider provider = providerResult.ServiceProvider();

    GattLocalCharacteristicParameters charParams;
    charParams.CharacteristicProperties(
        GattCharacteristicProperties::Read |
        GattCharacteristicProperties::Write |
        GattCharacteristicProperties::WriteWithoutResponse);
    charParams.ReadProtectionLevel(GattProtectionLevel::Plain);
    charParams.WriteProtectionLevel(GattProtectionLevel::Plain);

    GattLocalCharacteristicResult charResult =
        co_await provider.Service().CreateCharacteristicAsync(characteristicUuid, charParams);

    if (charResult.Error() != BluetoothError::Success)
    {
        std::cout << "创建 BLE 特征值失败，错误码: "
                  << static_cast<int>(charResult.Error()) << std::endl;
        co_return;
    }

    GattLocalCharacteristic characteristic = charResult.Characteristic();
    characteristic.ReadRequested(OnReadRequested);
    characteristic.WriteRequested(OnWriteRequested);

    provider.AdvertisementStatusChanged(
        [](GattServiceProvider const&, GattServiceProviderAdvertisementStatusChangedEventArgs const& args)
        {
            std::wcout << L"广播状态: " << static_cast<int>(args.Status()) << std::endl;
            if (args.Error() != BluetoothError::Success)
            {
                std::wcout << L"广播错误码: " << static_cast<int>(args.Error()) << std::endl;
            }
        });

    GattServiceProviderAdvertisingParameters advParams;
    advParams.IsDiscoverable(true);
    advParams.IsConnectable(true);

    provider.StartAdvertising(advParams);

    std::wcout << L"BLE 模拟器已启动" << std::endl;
    std::wcout << L"Service UUID: " << kServiceUuid << std::endl;
    std::wcout << L"Write UUID:   " << kCharacteristicUuid << std::endl;
    std::wcout << L"用 iPhone 的 LightBlue / nRF Connect 搜索并连接本电脑，然后向 FFE1 写入 F/B/L/R/S。" << std::endl;
    std::wcout << L"按回车退出..." << std::endl;

    std::string line;
    std::getline(std::cin, line);

    provider.StopAdvertising();
}

int main()
{
    init_apartment(apartment_type::multi_threaded);

    try
    {
        RunAsync().get();
    }
    catch (hresult_error const& e)
    {
        std::wcerr << L"程序异常: " << e.message().c_str()
                   << L" (0x" << std::hex << static_cast<uint32_t>(e.code()) << L")" << std::endl;
        return 1;
    }

    return 0;
}
