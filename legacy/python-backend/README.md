# Legacy FastAPI reference

This folder preserves the former Python backend source and tests for feature and schema migration reference. It is not used by the Spring Boot Docker image or Windows app launcher. New backend work belongs in `../../backend/src`.

To run legacy tests for comparison, install `requirements.txt` in a Python environment and run `python -m pytest` here. Do not run the old and new services against the same SQLite file at the same time.
