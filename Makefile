.PHONY: api-test api-package client-test client-analyze check

api-test:
	cd backend && mvn -B verify

api-package:
	cd backend && mvn -B package

client-test:
	cd personal_space_app && flutter test

client-analyze:
	cd personal_space_app && flutter analyze

check: api-test client-analyze client-test
