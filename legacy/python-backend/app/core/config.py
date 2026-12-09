from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    db_path: str = "./personal_space.sqlite3"
    api_host: str = "127.0.0.1"
    api_port: int = 8000
    ollama_base_url: str = "http://127.0.0.1:11434"
    ollama_model: str = "llama3.2:3b"
    # A larger local model can be selected for multi-step assistant reasoning
    # without changing API clients or the orchestration layer.
    ollama_reasoning_model: str | None = None
    ollama_request_timeout_seconds: int = 18
    local_api_key: str = ""

    model_config = SettingsConfigDict(
        env_prefix="PERSONAL_SPACE_",
        env_file=".env",
        extra="ignore",
    )


settings = Settings()
