import asyncio
from bleak import BleakScanner, BleakClient

async def main():
    print("正在扫描附近的蓝牙设备...")
    devices = await BleakScanner.discover()
    for d in devices:
        print(f"发现设备: {d.name} [{d.address}]")

if __name__ == "__main__":
    asyncio.run(main())
