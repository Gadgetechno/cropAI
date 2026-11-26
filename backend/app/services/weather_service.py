"""Weather forecasting service with Open-Meteo integration."""

import logging
from datetime import datetime, timedelta, timezone
from typing import NamedTuple

try:
    import httpx
    HAS_HTTPX = True
except ImportError:
    HAS_HTTPX = False

logger = logging.getLogger(__name__)

OPEN_METEO_API_URL = "https://api.open-meteo.com/v1/forecast"


class DayForecast(NamedTuple):
    """Single day forecast."""

    date: str
    high_temp: float
    low_temp: float
    humidity: float
    rainfall_mm: float
    condition: str


class WeatherForecast(NamedTuple):
    """7-day weather forecast."""

    location_name: str
    location_lat: float
    location_lon: float
    current_temp: float
    current_humidity: float
    current_condition: str
    forecast_days: list[DayForecast]
    fetched_at: datetime
    is_demo: bool = False


class WeatherService:
    """Service for weather forecasting from Open-Meteo API."""

    # Cache in-memory (5 minutes TTL)
    _cache = {}
    _cache_ttl_seconds = 300

    @staticmethod
    async def get_forecast(latitude: float, longitude: float) -> WeatherForecast:
        """
        Get 7-day weather forecast from Open-Meteo.
        
        Args:
            latitude: Coarse-rounded latitude
            longitude: Coarse-rounded longitude
            
        Returns:
            WeatherForecast with current weather + 7-day forecast
            
        Raises:
            ValueError: If API call fails
        """
        # Check cache
        cache_key = (latitude, longitude)
        if cache_key in WeatherService._cache:
            cached_time, forecast = WeatherService._cache[cache_key]
            if (datetime.now(timezone.utc) - cached_time).total_seconds() < WeatherService._cache_ttl_seconds:
                logger.debug(f"Returning cached weather for {latitude}, {longitude}")
                return forecast

        # Fetch from API
        if not HAS_HTTPX:
            logger.warning("httpx not installed; using mock weather data")
            return WeatherService._mock_forecast(latitude, longitude)

        try:
            forecast = await WeatherService._fetch_from_api(latitude, longitude)
        except Exception as e:
            logger.error(f"Failed to fetch weather from Open-Meteo: {e}")
            # Fallback to mock data
            forecast = WeatherService._mock_forecast(latitude, longitude)

        # Cache result
        WeatherService._cache[cache_key] = (datetime.now(timezone.utc), forecast)

        return forecast

    @staticmethod
    async def _fetch_from_api(latitude: float, longitude: float) -> WeatherForecast:
        """Fetch weather from Open-Meteo API."""
        async with httpx.AsyncClient() as client:
            # Get current and 7-day forecast
            response = await client.get(
                OPEN_METEO_API_URL,
                params={
                    "latitude": latitude,
                    "longitude": longitude,
                    "current": "temperature_2m,relative_humidity_2m,weather_code",
                    "daily": "weather_code,temperature_2m_max,temperature_2m_min,precipitation_sum,relative_humidity_2m_max",
                    "forecast_days": 7,
                    "timezone": "auto",
                },
                timeout=10.0,
            )
            response.raise_for_status()

            data = response.json()

            # Parse current weather
            current = data.get("current", {})
            current_temp = current.get("temperature_2m", 20.0)
            current_humidity = current.get("relative_humidity_2m", 50.0)
            weather_code = current.get("weather_code", 0)
            current_condition = WeatherService._code_to_condition(weather_code)

            # Parse daily forecast
            daily = data.get("daily", {})
            dates = daily.get("time", [])
            temps_max = daily.get("temperature_2m_max", [])
            temps_min = daily.get("temperature_2m_min", [])
            precip = daily.get("precipitation_sum", [])
            humidity = daily.get("relative_humidity_2m_max", [])
            weather_codes = daily.get("weather_code", [])

            forecast_days = []
            for i, date in enumerate(dates[:7]):
                day_forecast = DayForecast(
                    date=date,
                    high_temp=temps_max[i] if i < len(temps_max) else 20.0,
                    low_temp=temps_min[i] if i < len(temps_min) else 15.0,
                    humidity=humidity[i] if i < len(humidity) else 50.0,
                    rainfall_mm=precip[i] if i < len(precip) else 0.0,
                    condition=WeatherService._code_to_condition(weather_codes[i] if i < len(weather_codes) else 0),
                )
                forecast_days.append(day_forecast)

            # Get location name (not provided by API, use coordinates)
            location_name = f"{latitude:.2f}, {longitude:.2f}"

            return WeatherForecast(
                location_name=location_name,
                location_lat=latitude,
                location_lon=longitude,
                current_temp=current_temp,
                current_humidity=current_humidity,
                current_condition=current_condition,
                forecast_days=forecast_days,
                fetched_at=datetime.now(timezone.utc),
                is_demo=False,
            )

    @staticmethod
    def _mock_forecast(latitude: float, longitude: float) -> WeatherForecast:
        """Generate mock forecast for testing/offline."""
        logger.info(f"Generating mock weather forecast for {latitude}, {longitude}")

        # Generate 7 days of mock data
        forecast_days = []
        base_temp = 25.0
        for i in range(7):
            date = (datetime.now(timezone.utc) + timedelta(days=i)).date().isoformat()
            day_forecast = DayForecast(
                date=date,
                high_temp=base_temp + (i % 3),
                low_temp=base_temp - 5 + (i % 3),
                humidity=70 + (i % 20),
                rainfall_mm=float(i % 3) * 2,
                condition=["Sunny", "Cloudy", "Rainy"][i % 3],
            )
            forecast_days.append(day_forecast)

        return WeatherForecast(
            location_name=f"{latitude:.2f}, {longitude:.2f}",
            location_lat=latitude,
            location_lon=longitude,
            current_temp=base_temp,
            current_humidity=70.0,
            current_condition="Partly Cloudy",
            forecast_days=forecast_days,
            fetched_at=datetime.now(timezone.utc),
            is_demo=True,
        )

    @staticmethod
    def _code_to_condition(code: int) -> str:
        """Convert WMO weather code to human-readable condition."""
        # WMO Weather interpretation codes
        if code == 0:
            return "Clear sky"
        elif code == 1 or code == 2:
            return "Mostly clear"
        elif code == 3:
            return "Overcast"
        elif code == 45 or code == 48:
            return "Foggy"
        elif code in [51, 53, 55, 61, 63, 65, 80, 81, 82]:
            return "Rainy"
        elif code in [71, 73, 75, 77, 85, 86]:
            return "Snowy"
        elif code in [80, 81, 82]:
            return "Rain showers"
        else:
            return "Unknown"


# Synchronous wrapper for non-async contexts
def get_forecast_sync(latitude: float, longitude: float) -> WeatherForecast:
    """Synchronous wrapper for weather forecast (use async version in production)."""
    import asyncio

    # Try to get event loop, or create new one
    try:
        loop = asyncio.get_event_loop()
    except RuntimeError:
        loop = asyncio.new_event_loop()
        asyncio.set_event_loop(loop)

    return loop.run_until_complete(WeatherService.get_forecast(latitude, longitude))
