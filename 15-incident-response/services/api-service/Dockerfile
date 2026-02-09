FROM python:3.12-alpine
RUN apk add --no-cache curl
WORKDIR /app
COPY app.py .
EXPOSE 8081
CMD ["python", "-u", "app.py"]
