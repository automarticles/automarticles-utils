#!/bin/bash

# =================================================================
# Script de ATUALIZAÇÃO de contêineres n8n
# Adaptado do script MTC Fácil de Leo Borlot
# Foco: Atualizar uma instalação n8n existente para a versão mais recente.
# =================================================================

# --- CORES PARA MELHOR VISUALIZAÇÃO ---
export VER='\033[0;32m'
export YELLOW='\033[1;33m'
export RED='\033[0;31m'
export WHITE='\033[0m'

# --- FUNÇÃO PRINCIPAL DE ATUALIZAÇÃO ---
function update_n8n() {
    clear
    echo -e "${YELLOW}===========================================${WHITE}"
    echo -e "  ATUALIZADOR DE N8N (via Docker)        "
    echo -e "${YELLOW}===========================================${WHITE}\n"

    # 1. Listar todos os contêineres n8n existentes (ativos ou parados)
    echo -e "Procurando por contêineres n8n existentes..."
    N8N_CONTAINERS=($(sudo docker ps -a --filter "ancestor=n8nio/n8n" --format "{{.Names}}"))

    # Verifica se encontrou algum contêiner
    if [ ${#N8N_CONTAINERS[@]} -eq 0 ]; then
        echo -e "\n${RED}Nenhum contêiner n8n encontrado para atualizar. O script será encerrado.${WHITE}"
        exit 1
    fi

    # 2. Pedir ao usuário para escolher qual contêiner atualizar
    echo -e "\n${YELLOW}Contêineres n8n encontrados:${WHITE}"
    select CONTAINER_TO_UPDATE in "${N8N_CONTAINERS[@]}"; do
        if [ -n "$CONTAINER_TO_UPDATE" ]; then
            echo -e "\nVocê selecionou: ${VER}$CONTAINER_TO_UPDATE${WHITE}"
            break
        else
            echo -e "${RED}Seleção inválida. Tente novamente.${WHITE}"
        fi
    done

    # 3. Pedir confirmação final antes de continuar
    echo -e "\nO script irá parar, remover e recriar o contêiner ${VER}$CONTAINER_TO_UPDATE${WHITE} com a imagem mais recente."
    echo -e "Os dados de seus fluxos de trabalho (armazenados em volumes) serão mantidos."
    read -p "Você confirma a atualização? (s/n): " CONFIRM
    if [[ "$CONFIRM" != "s" && "$CONFIRM" != "S" ]]; then
        echo -e "\n${RED}Atualização cancelada pelo usuário.${WHITE}"
        exit 0
    fi

    # 4. Extrair a configuração do contêiner antigo
    echo -e "\nLendo a configuração do contêiner antigo..."
    # Usamos `docker inspect` para pegar todas as informações necessárias.
    # `jq` é uma ferramenta para processar JSON, ideal para isso. Se não tiver, instale com `sudo apt install jq`
    if ! command -v jq &> /dev/null; then
        echo -e "${RED}O comando 'jq' não foi encontrado. Por favor, instale com 'sudo apt-get install jq' e tente novamente.${WHITE}"
        exit 1
    fi

    INSPECT_JSON=$(sudo docker inspect "$CONTAINER_TO_UPDATE")
    IMAGE_NAME="n8nio/n8n:latest" # Forçamos a atualização para a imagem mais recente
    
    # Constrói os argumentos para o novo comando `docker run`
    RUN_ARGS=()

    # Nome, restart policy
    RUN_ARGS+=("-d" "--name" "$CONTAINER_TO_UPDATE")
    RESTART_POLICY=$(echo $INSPECT_JSON | jq -r '.[0].HostConfig.RestartPolicy.Name')
    if [ "$RESTART_POLICY" != "null" ]; then
         RUN_ARGS+=("--restart" "$RESTART_POLICY")
    fi

    # Mapeamento de Volumes
    VOLUMES=$(echo $INSPECT_JSON | jq -r '.[0].HostConfig.Binds[]')
    for VOL in $VOLUMES; do
        RUN_ARGS+=("-v" "$VOL")
    done

    # Variáveis de Ambiente
    ENV_VARS=$(echo $INSPECT_JSON | jq -r '.[0].Config.Env[]')
    for ENV in $ENV_VARS; do
        RUN_ARGS+=("-e" "$ENV")
    done

    # Redes
    NETWORKS=$(echo $INSPECT_JSON | jq -r '.[0].NetworkSettings.Networks | keys[]')
    for NET in $NETWORKS; do
        RUN_ARGS+=("--network" "$NET")
    done
    
    echo -e "${VER}Configuração extraída com sucesso.${WHITE}"

    # 5. Executar o processo de atualização
    echo -e "\n${YELLOW}--- INICIANDO PROCESSO DE ATUALIZAÇÃO ---${WHITE}"

    echo -e "\n1/4: Baixando a imagem mais recente do n8n..."
    sudo docker pull $IMAGE_NAME
    if [ $? -ne 0 ]; then
        echo -e "${RED}Falha ao baixar a imagem do Docker. Abortando.${WHITE}"
        exit 1
    fi

    echo -e "\n2/4: Parando o contêiner atual (${CONTAINER_TO_UPDATE})..."
    sudo docker stop "$CONTAINER_TO_UPDATE"

    echo -e "\n3/4: Removendo o contêiner antigo..."
    sudo docker rm "$CONTAINER_TO_UPDATE"

    echo -e "\n4/4: Criando o novo contêiner com a imagem atualizada..."
    sudo docker run "${RUN_ARGS[@]}" "$IMAGE_NAME"

    if [ $? -eq 0 ]; then
        echo -e "\n${VER}=====================================================${WHITE}"
        echo -e "${VER}  ATUALIZAÇÃO CONCLUÍDA COM SUCESSO!            ${WHITE}"
        echo -e "${VER}=====================================================${WHITE}"
        echo -e "O contêiner ${YELLOW}$CONTAINER_TO_UPDATE${WHITE} foi recriado com a versão mais recente."
        echo -e "Pode levar um ou dois minutos para que o serviço esteja totalmente online."
    else
        echo -e "\n${RED}=====================================================${WHITE}"
        echo -e "${RED}  OCORREU UM ERRO DURANTE A ATUALIZAÇÃO!       ${WHITE}"
        echo -e "${RED}=====================================================${WHITE}"
        echo -e "Não foi possível iniciar o novo contêiner. Verifique os logs do Docker com o comando:"
        echo -e "${YELLOW}sudo docker logs $CONTAINER_TO_UPDATE${WHITE}"
    fi
}

# --- EXECUÇÃO DO SCRIPT ---
update_n8n
