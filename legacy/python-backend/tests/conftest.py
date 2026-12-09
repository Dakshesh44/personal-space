import os

os.environ["PERSONAL_SPACE_DB_PATH"] = ":memory:"
os.environ["PERSONAL_SPACE_LOCAL_API_KEY"] = "test-key"

import pytest
from fastapi.testclient import TestClient

from app.db.base import Base, engine
from app.main import app


@pytest.fixture(autouse=True)
def reset_db():
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)
    yield


@pytest.fixture
def client():
    return TestClient(app)
