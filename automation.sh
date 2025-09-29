#!/bin/bash
# Script de automatización de CI/CD



echo "¡Script de CI/CD ejecutado correctamente!"

#modo depuracion descomentar el set -x
set -x

# Colores para mensajes
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color


# Variables principales (definidas al inicio)
PROJECT_VERSION=$(get_version)
REPO_NAME=$(basename -s .git "$(git config --get remote.origin.url 2>/dev/null)")
BRANCH_NAME=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)
DOCKER_IMAGE="ci-cd-automation-app"
CONTAINER_NAME="ci-cd-automation-container"
PORT=3000
DOCKER_REGISTRY=""
LOG_FILE="ci_cd_automation.log"

# Leer parámetros de entrada
while [[ $# -gt 0 ]]; do
    case $1 in
        --port)
            PORT="$2"
            shift 2
            ;;
        --registry)
            DOCKER_REGISTRY="$2"
            shift 2
            ;;
        *)
            echo "Uso: $0 [--port <puerto>] [--registry <registro>]"
            exit 1
            ;;
    esac
done

# Ajustar nombre de imagen si se especifica un registro
if [ -n "$DOCKER_REGISTRY" ]; then
    DOCKER_IMAGE="$DOCKER_REGISTRY/ci-cd-automation-app"
fi

# Función para imprimir mensajes con color
print_message() {
    local color=$1
    local message=$2
    echo -e "${color}${message}${NC}"
> "$LOG_FILE"

}

#Leer version desde package.json
if [ -f package.json ]; then
    APP_VERSION=$(jq -r '.version' package.json)
    print_message $GREEN "Versión de la aplicación leída desde package.json: $APP_VERSION"
else
    print_message $YELLOW "package.json no encontrado. Usando versión por defecto: $APP_VERSION"
fi

# Verificar herramientas necesarias
check_tools() {
    local missing=0
    for tool in git docker jq; do
        if command -v $tool &>/dev/null; then
            print_message $GREEN "$tool está instalado."
        else
            print_message $RED "$tool no está instalado."
            missing=1
        fi
    done
    if [ $missing -eq 1 ]; then
        print_message $RED "Faltan herramientas requeridas. Abortando script."
        exit 1
    fi
}

# Obtener información del último commit
LAST_COMMIT_AUTHOR=$(git log -1 --pretty=format:'%an')
LAST_COMMIT_EMAIL=$(git log -1 --pretty=format:'%ae')

check_tools
print_message $YELLOW "Último commit realizado por: $LAST_COMMIT_AUTHOR <$LAST_COMMIT_EMAIL>"

print_message $YELLOW "Versión detectada del proyecto: $PROJECT_VERSION"
print_message $GREEN "Repositorio: $REPO_NAME"

########################################
#Construir Dockerfile
print_message $YELLOW "Creando Dockerfile..."
cat <<EOF > Dockerfile
FROM node:18-alpine
LABEL org.opencontainers.image.authors="RoxsRoss"
RUN apk add --update python3 make bash g++\
&& rm -rf /var/cache/apk/*
WORKDIR /app
COPY package*.json ./
RUN npm install
COPY . .
EXPOSE 3000
CMD ["npm", "start"]
EOF

########################################
# Construir la imagen Docker
print_message $YELLOW "Construyendo la imagen Docker: $DOCKER_IMAGE"

if docker build -t $DOCKER_IMAGE .; then
    print_message $GREEN "Imagen Docker construida exitosamente: $DOCKER_IMAGE"
else
    print_message $RED "Error al construir la imagen Docker."
    exit 1
fi

########################################
# Simular despliegue: ejecutar el contenedor localmente
print_message $YELLOW "Eliminando contenedor anterior (si existe)..."
docker rm -f $CONTAINER_NAME 2>/dev/null
print_message $YELLOW "Iniciando el contenedor: $CONTAINER_NAME en el puerto $PORT..."
docker run -d --name $CONTAINER_NAME -p $PORT:3000 $DOCKER_IMAGE
if [ $? -eq 0 ]; then
    print_message $GREEN "Contenedor iniciado correctamente."
    print_message $YELLOW "Puedes acceder a la app en: http://localhost:$PORT"
else
    print_message $RED "Error al iniciar el contenedor."
    exit 1
fi

# Prueba básica: esperar a que el contenedor esté listo y hacer un curl
print_message $YELLOW "Ejecutando prueba básica en el contenedor..."
for i in {1..10}; do
    sleep 2
    if curl -s http://localhost:$PORT > /dev/null; then
        print_message $GREEN "Prueba exitosa: la aplicación respondió en http://localhost:$PORT"
        break
    else
        print_message $YELLOW "Esperando que la aplicación esté lista... (intento $i)"
    fi
    if [ $i -eq 10 ]; then
        print_message $RED "La aplicación no respondió después de varios intentos."
        exit 1
    fi
done

# Fin del script
set +x