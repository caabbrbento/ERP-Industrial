BEGIN;

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

CREATE TYPE status_sanitario_enum AS ENUM (
    'QUARENTENA', 'EM_ANALISE', 'APROVADO', 'REPROVADO',
    'BLOQUEADO_EXCURSAO', 'VENCIDO', 'RECOLHIDO_RECALL'
);

CREATE TYPE tipo_material_enum AS ENUM (
    'IFA', 'EXCIPIENTE', 'EMBALAGEM_PRIMARIA', 'EMBALAGEM_SECUNDARIA',
    'INTERMEDIARIO', 'PRODUTO_ACABADO', 'TERAPIA_AVANCADA'
);

CREATE TYPE nivel_agregacao_enum AS ENUM (
    'UNIDADE', 'CAIXA_EMBARQUE', 'FARDO', 'PALETE'
);

CREATE TYPE acao_auditoria_enum AS ENUM (
    'INSERT', 'UPDATE', 'ATTEMPTED_DELETE', 'ELECTRONIC_SIGNATURE'
);

CREATE TYPE status_ordem_producao_enum AS ENUM (
    'PLANEJADA', 'EM_PRODUCAO', 'CONCLUIDA', 'CANCELADA', 'BLOQUEADA'
);

CREATE TYPE status_documento_enum AS ENUM (
    'RASCUNHO', 'EM_REVISAO', 'APROVADO', 'REPROVADO', 'VENCIDO'
);

CREATE TYPE status_desvio_enum AS ENUM (
    'ABERTO', 'EM_INVESTIGACAO', 'PLANO_ACAO', 'VERIFICACAO_EFICACIA',
    'ENCERRADO', 'CANCELADO'
);

CREATE TYPE tipo_movimento_enum AS ENUM (
    'ENTRADA', 'SAIDA', 'ADJUSTE', 'DEVOLUCAO'
);

CREATE TYPE tipo_assinatura_enum AS ENUM (
    'APROVAR_MASTER_FORMULA', 'LIBERAR_LOTE', 'ENCERRAR_CAPA',
    'ASSINAR_EBMR', 'OUTRO'
);

CREATE TYPE status_execucao_enum AS ENUM (
    'PENDENTE', 'EM_ANDAMENTO', 'CONCLUIDO', 'BLOQUEADO'
);

CREATE TYPE severidade_enum AS ENUM (
    'BAIXO', 'MEDIA', 'ALTA', 'CRITICA'
);

CREATE TYPE tipo_licenca_enum AS ENUM (
    'AFE', 'AE', 'POLICIA_FEDERAL', 'EXERCITO', 'DEA', 'OUTRO'
);

CREATE TABLE usuarios (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    matricula VARCHAR(50) UNIQUE NOT NULL,
    nome_completo VARCHAR(150) NOT NULL,
    email VARCHAR(150) UNIQUE NOT NULL,
    cargo VARCHAR(100) NOT NULL,
    conselho_classe VARCHAR(50),
    senha_hash TEXT NOT NULL,
    pin_assinatura_hash TEXT NOT NULL,
    ativo BOOLEAN DEFAULT TRUE,
    criado_em TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE permissoes (
    codigo VARCHAR(100) PRIMARY KEY,
    descricao VARCHAR(200) NOT NULL
);

CREATE TABLE usuarios_permissoes (
    usuario_id UUID NOT NULL REFERENCES usuarios(id) ON DELETE CASCADE,
    permissao_codigo VARCHAR(100) NOT NULL REFERENCES permissoes(codigo) ON DELETE CASCADE,
    PRIMARY KEY (usuario_id, permissao_codigo)
);

CREATE TABLE pops_treinamentos (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo_pop VARCHAR(50) UNIQUE NOT NULL,
    titulo VARCHAR(200) NOT NULL,
    versao VARCHAR(20) NOT NULL,
    validade_meses INT NOT NULL DEFAULT 12
);

CREATE TABLE usuarios_pops (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    usuario_id UUID NOT NULL REFERENCES usuarios(id),
    pop_id UUID NOT NULL REFERENCES pops_treinamentos(id),
    data_treinamento DATE NOT NULL DEFAULT CURRENT_DATE,
    validade DATE NOT NULL,
    UNIQUE (usuario_id, pop_id)
);

CREATE TABLE audit_trail (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tabel_auditada VARCHAR(100) NOT NULL,
    registro_id UUID,
    acao acao_auditoria_enum NOT NULL,
    usuario_id UUID REFERENCES usuarios(id),
    usuario_matricula VARCHAR(50),
    usuario_nome VARCHAR(150),
    usuario_cargo VARCHAR(100),
    timestamp_utc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    dados_anteriores JSONB,
    dados_novos JSONB,
    justificativa TEXT NOT NULL
);

CREATE TABLE electronic_signatures (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    registro_tipo VARCHAR(100) NOT NULL,
    registro_id UUID NOT NULL,
    usuario_id UUID NOT NULL REFERENCES usuarios(id),
    signature_meaning tipo_assinatura_enum NOT NULL,
    record_hash TEXT NOT NULL,
    signed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    justificativa TEXT NOT NULL
);

CREATE TABLE licencas_sanitarias (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    titular_nome VARCHAR(200) NOT NULL,
    numero VARCHAR(100) UNIQUE NOT NULL,
    tipo tipo_licenca_enum NOT NULL,
    emissor VARCHAR(150),
    emissao DATE,
    vencimento DATE NOT NULL,
    ativo BOOLEAN DEFAULT TRUE
);

CREATE TABLE validacao_sistemas (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    sistema_nome VARCHAR(150) NOT NULL,
    versao VARCHAR(50),
    tipo_qualificacao VARCHAR(10) CHECK (tipo_qualificacao IN ('IQ', 'OQ', 'PQ')),
    protocolo VARCHAR(100),
    status status_documento_enum NOT NULL DEFAULT 'RASCUNHO',
    evidencias TEXT[],
    aprovado_por UUID REFERENCES usuarios(id),
    aprovado_em TIMESTAMPTZ
);

CREATE TABLE fornecedores (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    nome VARCHAR(200) NOT NULL,
    cnpj VARCHAR(18) UNIQUE,
    licenca_id UUID REFERENCES licencas_sanitarias(id),
    homologado BOOLEAN DEFAULT FALSE,
    homologado_em DATE
);

CREATE TABLE materiais (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo VARCHAR(50) UNIQUE NOT NULL,
    nome VARCHAR(200) NOT NULL,
    tipo tipo_material_enum NOT NULL,
    unidade_medida VARCHAR(20) NOT NULL,
    ativo BOOLEAN DEFAULT TRUE
);

CREATE TABLE lotes_materiais (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    material_id UUID NOT NULL REFERENCES materiais(id),
    fornecedor_id UUID REFERENCES fornecedores(id),
    numero_lote VARCHAR(100) NOT NULL,
    data_recebimento DATE NOT NULL DEFAULT CURRENT_DATE,
    validade DATE NOT NULL,
    status_sanitario status_sanitario_enum NOT NULL DEFAULT 'QUARENTENA',
    potencia_real_coa NUMERIC(10,4),
    coa JSONB,
    UNIQUE (material_id, numero_lote),
    CHECK (validade >= data_recebimento)
);

CREATE TABLE master_formulas (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo VARCHAR(50) NOT NULL,
    versao VARCHAR(20) NOT NULL,
    status status_documento_enum NOT NULL DEFAULT 'RASCUNHO',
    rendimento_teorico NUMERIC(14,4),
    criado_por UUID REFERENCES usuarios(id),
    aprovado_por UUID REFERENCES usuarios(id),
    aprovado_em TIMESTAMPTZ,
    UNIQUE (codigo, versao)
);

CREATE TABLE master_formula_itens (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    formula_id UUID NOT NULL REFERENCES master_formulas(id) ON DELETE CASCADE,
    material_id UUID NOT NULL REFERENCES materiais(id),
    quantidade NUMERIC(14,4) NOT NULL CHECK (quantidade > 0),
    unidade_medida VARCHAR(20) NOT NULL,
    ordem INT NOT NULL DEFAULT 0
);

CREATE TABLE produtos (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo VARCHAR(50) UNIQUE NOT NULL,
    nome VARCHAR(200) NOT NULL,
    master_formula_id UUID REFERENCES master_formulas(id),
    ativo BOOLEAN DEFAULT TRUE
);

CREATE TABLE equipamentos (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo VARCHAR(50) UNIQUE NOT NULL,
    nome VARCHAR(200) NOT NULL,
    localizacao VARCHAR(150),
    ativo BOOLEAN DEFAULT TRUE
);

CREATE TABLE calibracoes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    equipamento_id UUID NOT NULL REFERENCES equipamentos(id),
    data_calibracao DATE NOT NULL,
    validade DATE NOT NULL,
    certificado VARCHAR(100),
    laboratorio VARCHAR(200),
    CHECK (validade >= data_calibracao)
);

CREATE TABLE line_clearances (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    equipamento_id UUID NOT NULL REFERENCES equipamentos(id),
    realizado_por UUID NOT NULL REFERENCES usuarios(id),
    realizado_em TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    checklist JSONB NOT NULL,
    status BOOLEAN DEFAULT TRUE
);

CREATE TABLE ordens_producao (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    produto_id UUID NOT NULL REFERENCES produtos(id),
    quantidade_planejada NUMERIC(14,4) NOT NULL CHECK (quantidade_planejada > 0),
    unidade_medida VARCHAR(20) NOT NULL,
    data_inicio_planejada TIMESTAMPTZ,
    data_fim_planejada TIMESTAMPTZ,
    status status_ordem_producao_enum NOT NULL DEFAULT 'PLANEJADA',
    line_clearance_id UUID REFERENCES line_clearances(id),
    criado_por UUID REFERENCES usuarios(id)
);

CREATE TABLE ebmr_registros (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    ordem_id UUID NOT NULL REFERENCES ordens_producao(id),
    etapa VARCHAR(150) NOT NULL,
    parametros JSONB,
    status status_execucao_enum NOT NULL DEFAULT 'PENDENTE',
    executado_por UUID REFERENCES usuarios(id),
    executado_em TIMESTAMPTZ,
    assinatura_id UUID REFERENCES electronic_signatures(id)
);

CREATE TABLE lotes_produto (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    produto_id UUID NOT NULL REFERENCES produtos(id),
    ordem_id UUID NOT NULL REFERENCES ordens_producao(id),
    numero_lote VARCHAR(100) NOT NULL,
    data_producao DATE NOT NULL DEFAULT CURRENT_DATE,
    validade DATE NOT NULL,
    status_sanitario status_sanitario_enum NOT NULL DEFAULT 'QUARENTENA',
    rendimento_real NUMERIC(14,4),
    UNIQUE (produto_id, numero_lote),
    CHECK (validade >= data_producao)
);

CREATE TABLE planos_amostragem (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    lote_material_id UUID REFERENCES lotes_materiais(id),
    lote_produto_id UUID REFERENCES lotes_produto(id),
    plano VARCHAR(100) NOT NULL,
    criado_em TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CHECK (lote_material_id IS NOT NULL OR lote_produto_id IS NOT NULL)
);

CREATE TABLE ordens_analise (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    amostragem_id UUID NOT NULL REFERENCES planos_amostragem(id),
    tipo_analise VARCHAR(100) NOT NULL,
    status status_execucao_enum NOT NULL DEFAULT 'PENDENTE',
    solicitado_em TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE resultados_analise (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    ordem_analise_id UUID NOT NULL REFERENCES ordens_analise(id),
    parametro VARCHAR(150) NOT NULL,
    resultado VARCHAR(200) NOT NULL,
    especificacao VARCHAR(200),
    conforme BOOLEAN,
    laudo JSONB,
    analisado_em TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE certificados_analise (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    ordem_analise_id UUID NOT NULL REFERENCES ordens_analise(id),
    numero_coa VARCHAR(100) UNIQUE NOT NULL,
    emitido_em TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    pdf_url TEXT,
    hash_arquivo TEXT
);

CREATE TABLE desvios (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    numero VARCHAR(50) UNIQUE NOT NULL,
    lote_produto_id UUID REFERENCES lotes_produto(id),
    ordem_id UUID REFERENCES ordens_producao(id),
    descricao TEXT NOT NULL,
    severidade severidade_enum NOT NULL,
    status status_desvio_enum NOT NULL DEFAULT 'ABERTO',
    aberto_por UUID REFERENCES usuarios(id),
    aberto_em TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE capas (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    desvio_id UUID NOT NULL REFERENCES desvios(id),
    acao TEXT NOT NULL,
    responsavel_id UUID REFERENCES usuarios(id),
    prazo DATE,
    status status_desvio_enum NOT NULL DEFAULT 'ABERTO',
    encerrado_em TIMESTAMPTZ,
    assinatura_id UUID REFERENCES electronic_signatures(id)
);

CREATE TABLE controles_mudanca (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    numero VARCHAR(50) UNIQUE NOT NULL,
    descricao TEXT NOT NULL,
    status status_documento_enum NOT NULL DEFAULT 'RASCUNHO',
    solicitado_por UUID REFERENCES usuarios(id),
    solicitado_em TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE clientes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    nome VARCHAR(200) NOT NULL,
    documento VARCHAR(30) UNIQUE,
    ativo BOOLEAN DEFAULT TRUE
);

CREATE TABLE estoques (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    lote_material_id UUID REFERENCES lotes_materiais(id),
    lote_produto_id UUID REFERENCES lotes_produto(id),
    localizacao VARCHAR(150) NOT NULL,
    quantidade NUMERIC(14,4) NOT NULL DEFAULT 0 CHECK (quantidade >= 0),
    CHECK (lote_material_id IS NOT NULL OR lote_produto_id IS NOT NULL)
);

CREATE TABLE movimentacoes_estoque (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    estoque_id UUID NOT NULL REFERENCES estoques(id),
    tipo tipo_movimento_enum NOT NULL,
    quantidade NUMERIC(14,4) NOT NULL CHECK (quantidade > 0),
    motivo TEXT,
    realizado_por UUID REFERENCES usuarios(id),
    realizado_em TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE zonas_termicas (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo VARCHAR(50) UNIQUE NOT NULL,
    nome VARCHAR(150) NOT NULL,
    temperatura_min NUMERIC(5,2) NOT NULL,
    temperatura_max NUMERIC(5,2) NOT NULL,
    CHECK (temperatura_min < temperatura_max)
);

CREATE TABLE leituras_temperature (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    zona_id UUID NOT NULL REFERENCES zonas_termicas(id),
    lote_produto_id UUID REFERENCES lotes_produto(id),
    temperatura NUMERIC(5,2) NOT NULL,
    lida_em TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE excursions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    leitura_id UUID NOT NULL REFERENCES leituras_temperature(id),
    lote_produto_id UUID REFERENCES lotes_produto(id),
    inicio_em TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    fim_em TIMESTAMPTZ,
    descricao TEXT
);

CREATE TABLE unidades_serializadas (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    lote_produto_id UUID NOT NULL REFERENCES lotes_produto(id),
    ium VARCHAR(100) UNIQUE NOT NULL,
    nivel nivel_agregacao_enum NOT NULL DEFAULT 'UNIDADE',
    status_sanitario status_sanitario_enum NOT NULL DEFAULT 'QUARENTENA',
    criado_em TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE agregacoes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    parent_id UUID NOT NULL REFERENCES unidades_serializadas(id),
    child_id UUID NOT NULL REFERENCES unidades_serializadas(id),
    nivel nivel_agregacao_enum NOT NULL,
    criado_em TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (parent_id, child_id),
    CHECK (parent_id <> child_id)
);

CREATE TABLE expedicoes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    cliente_id UUID NOT NULL REFERENCES clientes(id),
    data_expedicao DATE NOT NULL DEFAULT CURRENT_DATE,
    endereco TEXT,
    status status_execucao_enum NOT NULL DEFAULT 'PENDENTE'
);

CREATE TABLE expedicao_itens (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    expedicao_id UUID NOT NULL REFERENCES expedicoes(id) ON DELETE CASCADE,
    unidade_id UUID NOT NULL REFERENCES unidades_serializadas(id),
    quantidade INT NOT NULL DEFAULT 1 CHECK (quantidade > 0)
);

CREATE TABLE devolucoes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    expedicao_id UUID NOT NULL REFERENCES expedicoes(id),
    data_devolucao DATE NOT NULL DEFAULT CURRENT_DATE,
    motivo TEXT NOT NULL,
    triagem status_documento_enum NOT NULL DEFAULT 'RASCUNHO',
    reintegrado BOOLEAN DEFAULT FALSE
);

CREATE TABLE recalls (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    lote_produto_id UUID NOT NULL REFERENCES lotes_produto(id),
    motivo TEXT NOT NULL,
    aberto_em TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    encerrado_em TIMESTAMPTZ,
    status status_execucao_enum NOT NULL DEFAULT 'EM_ANDAMENTO'
);

CREATE TABLE contratos (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    cliente_id UUID NOT NULL REFERENCES clientes(id),
    numero VARCHAR(100) UNIQUE NOT NULL,
    inicio DATE,
    fim DATE,
    valor NUMERIC(14,2),
    status status_documento_enum NOT NULL DEFAULT 'RASCUNHO'
);

CREATE TABLE precos_regulados (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    produto_id UUID NOT NULL REFERENCES produtos(id),
    pf NUMERIC(14,2) NOT NULL,
    pmc NUMERIC(14,2) NOT NULL,
    vigencia_inicio DATE NOT NULL,
    vigencia_fim DATE,
    UNIQUE (produto_id, vigencia_inicio)
);

CREATE TABLE custos_lotes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    lote_produto_id UUID NOT NULL REFERENCES lotes_produto(id),
    custo_padrao NUMERIC(14,2) NOT NULL DEFAULT 0,
    custo_real NUMERIC(14,2) NOT NULL DEFAULT 0,
    apurado_em TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (lote_produto_id)
);

CREATE TABLE residuos (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    material_id UUID REFERENCES materiais(id),
    tipo_residuo VARCHAR(100) NOT NULL,
    quantidade NUMERIC(14,4) NOT NULL,
    unidade_medida VARCHAR(20) NOT NULL,
    destino VARCHAR(200),
    manifesto VARCHAR(100),
    gerado_em TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE fispq (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    material_id UUID NOT NULL UNIQUE REFERENCES materiais(id),
    versao VARCHAR(20) NOT NULL,
    conteudo JSONB NOT NULL,
    emitido_em TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE estudos_estabilidade (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    lote_produto_id UUID NOT NULL REFERENCES lotes_produto(id),
    condicoes VARCHAR(150) NOT NULL,
    inicio DATE NOT NULL,
    fim_previso DATE,
    resultados JSONB
);

CREATE TABLE chain_of_custody (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    lote_produto_id UUID NOT NULL REFERENCES lotes_produto(id),
    responsavel_id UUID NOT NULL REFERENCES usuarios(id),
    evento VARCHAR(100) NOT NULL,
    registrado_em TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    localizacao VARCHAR(150)
);

CREATE OR REPLACE FUNCTION fn_audit_critical() RETURNS trigger AS $$
DECLARE
    v_usuario_id UUID := NULLIF(current_setting('app.user_id', true), '')::uuid;
    v_matricula VARCHAR(50);
    v_nome VARCHAR(150);
    v_cargo VARCHAR(100);
    v_justificativa TEXT := COALESCE(
        NULLIF(current_setting('app.justificativa', true), ''),
        'Sem justificativa informada'
    );
BEGIN
    IF v_usuario_id IS NOT NULL THEN
        SELECT matricula, nome_completo, cargo
          INTO v_matricula, v_nome, v_cargo
          FROM usuarios
         WHERE id = v_usuario_id;
    END IF;

    IF TG_OP = 'DELETE' THEN
        INSERT INTO audit_trail (
            tabel_auditada, registro_id, acao, usuario_id,
            usuario_matricula, usuario_nome, usuario_cargo,
            dados_anteriores, justificativa
        ) VALUES (
            TG_TABLE_NAME, OLD.id, 'ATTEMPTED_DELETE', v_usuario_id,
            v_matricula, v_nome, v_cargo, to_jsonb(OLD), v_justificativa
        );
        RETURN NULL;
    ELSIF TG_OP = 'UPDATE' THEN
        INSERT INTO audit_trail (
            tabel_auditada, registro_id, acao, usuario_id,
            usuario_matricula, usuario_nome, usuario_cargo,
            dados_anteriores, dados_novos, justificativa
        ) VALUES (
            TG_TABLE_NAME, NEW.id, 'UPDATE', v_usuario_id,
            v_matricula, v_nome, v_cargo, to_jsonb(OLD), to_jsonb(NEW), v_justificativa
        );
        RETURN NEW;
    ELSE
        INSERT INTO audit_trail (
            tabel_auditada, registro_id, acao, usuario_id,
            usuario_matricula, usuario_nome, usuario_cargo,
            dados_anteriores, dados_novos, justificativa
        ) VALUES (
            TG_TABLE_NAME, NEW.id, 'INSERT', v_usuario_id,
            v_matricula, v_nome, v_cargo, NULL, to_jsonb(NEW), v_justificativa
        );
        RETURN NEW;
    END IF;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION fn_block_audit_modification() RETURNS trigger AS $$
BEGIN
    RAISE EXCEPTION 'Audit trail imutável';
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION fn_enforce_initial_quarantine() RETURNS trigger AS $$
BEGIN
    IF NEW.status_sanitario <> 'QUARENTENA' THEN
        RAISE EXCEPTION 'Lotes devem nascer em QUARENTENA';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION fn_validate_lot_release() RETURNS trigger AS $$
BEGIN
    IF NEW.status_sanitario = 'APROVADO'
       AND OLD.status_sanitario IS DISTINCT FROM 'APROVADO' THEN
        IF NOT EXISTS (
            SELECT 1
              FROM electronic_signatures
             WHERE registro_tipo = TG_TABLE_NAME
               AND registro_id = NEW.id
               AND signature_meaning = 'LIBERAR_LOTE'
        ) THEN
            RAISE EXCEPTION 'Liberação de lote requer assinatura eletrônica';
        END IF;
    END IF;

    IF OLD.status_sanitario = 'APROVADO' AND NEW.status_sanitario = 'QUARENTENA' THEN
        RAISE EXCEPTION 'Transição de status não permitida';
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION fn_block_invalid_stock_movement() RETURNS trigger AS $$
DECLARE
    v_status status_sanitario_enum;
    v_validade DATE;
    v_disponivel NUMERIC(14,4);
BEGIN
    SELECT COALESCE(lm.status_sanitario, lp.status_sanitario),
           COALESCE(lm.validade, lp.validade),
           e.quantidade
      INTO v_status, v_validade, v_disponivel
      FROM estoques e
      LEFT JOIN lotes_materiais lm ON lm.id = e.lote_material_id
      LEFT JOIN lotes_produto lp ON lp.id = e.lote_produto_id
     WHERE e.id = NEW.estoque_id;

    IF NEW.tipo_movimento = 'SAIDA' THEN
        IF v_status IS DISTINCT FROM 'APROVADO' THEN
            RAISE EXCEPTION 'Consumo bloqueado: lote não aprovado';
        END IF;
        IF v_validade < CURRENT_DATE THEN
            RAISE EXCEPTION 'Consumo bloqueado: lote vencido';
        END IF;
        IF v_disponivel < NEW.quantidade THEN
            RAISE EXCEPTION 'Estoque insuficiente';
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION fn_apply_stock_movement() RETURNS trigger AS $$
BEGIN
    IF NEW.tipo_movimento IN ('ENTRADA', 'DEVOLUCAO') THEN
        UPDATE estoques
           SET quantidade = quantidade + NEW.quantidade
         WHERE id = NEW.estoque_id;
    ELSIF NEW.tipo_movimento = 'SAIDA' THEN
        UPDATE estoques
           SET quantidade = quantidade - NEW.quantidade
         WHERE id = NEW.estoque_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION fn_process_temperature_reading() RETURNS trigger AS $$
DECLARE
    v_min NUMERIC(5,2);
    v_max NUMERIC(5,2);
BEGIN
    SELECT temperatura_min, temperatura_max
      INTO v_min, v_max
      FROM zonas_termicas
     WHERE id = NEW.zona_id;

    IF NEW.temperatura < v_min OR NEW.temperatura > v_max THEN
        INSERT INTO excursions (leitura_id, lote_produto_id)
        VALUES (NEW.id, NEW.lote_produto_id);

        IF NEW.lote_produto_id IS NOT NULL THEN
            UPDATE lotes_produto
               SET status_sanitario = 'BLOQUEADO_EXCURSAO'
             WHERE id = NEW.lote_produto_id
               AND status_sanitario = 'APROVADO';
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER audit_trail_immutable
BEFORE UPDATE OR DELETE ON audit_trail
FOR EACH ROW EXECUTE FUNCTION fn_block_audit_modification();

CREATE TRIGGER trg_audit_master_formulas
BEFORE INSERT OR UPDATE OR DELETE ON master_formulas
FOR EACH ROW EXECUTE FUNCTION fn_audit_critical();

CREATE TRIGGER trg_audit_lotes_materiais
BEFORE INSERT OR UPDATE OR DELETE ON lotes_materiais
FOR EACH ROW EXECUTE FUNCTION fn_audit_critical();

CREATE TRIGGER trg_audit_lotes_produto
BEFORE INSERT OR UPDATE OR DELETE ON lotes_produto
FOR EACH ROW EXECUTE FUNCTION fn_audit_critical();

CREATE TRIGGER trg_audit_estoques
BEFORE INSERT OR UPDATE OR DELETE ON estoques
FOR EACH ROW EXECUTE FUNCTION fn_audit_critical();

CREATE TRIGGER trg_quarantine_lotes_materiais
BEFORE INSERT ON lotes_materiais
FOR EACH ROW EXECUTE FUNCTION fn_enforce_initial_quarantine();

CREATE TRIGGER trg_quarantine_lotes_produto
BEFORE INSERT ON lotes_produto
FOR EACH ROW EXECUTE FUNCTION fn_enforce_initial_quarantine();

CREATE TRIGGER trg_release_lotes_materiais
BEFORE UPDATE OF status_sanitario ON lotes_materiais
FOR EACH ROW EXECUTE FUNCTION fn_validate_lot_release();

CREATE TRIGGER trg_release_lotes_produto
BEFORE UPDATE OF status_sanitario ON lotes_produto
FOR EACH ROW EXECUTE FUNCTION fn_validate_lot_release();

CREATE TRIGGER trg_block_stock_movement
BEFORE INSERT ON movimentacoes_estoque
FOR EACH ROW EXECUTE FUNCTION fn_block_invalid_stock_movement();

CREATE TRIGGER trg_apply_stock_movement
AFTER INSERT ON movimentacoes_estoque
FOR EACH ROW EXECUTE FUNCTION fn_apply_stock_movement();

CREATE TRIGGER trg_temperature_reading
AFTER INSERT ON leituras_temperature
FOR EACH ROW EXECUTE FUNCTION fn_process_temperature_reading();

CREATE INDEX idx_audit_trail_registro ON audit_trail (tabel_auditada, registro_id);
CREATE INDEX idx_audit_trail_usuario ON audit_trail (usuario_id, timestamp_utc);
CREATE INDEX idx_signatures_registro ON electronic_signatures (registro_tipo, registro_id);
CREATE INDEX idx_lotes_materiais_status ON lotes_materiais (status_sanitario, validade);
CREATE INDEX idx_lotes_produto_status ON lotes_produto (status_sanitario, validade);
CREATE INDEX idx_estoques_localizacao ON estoques (localizacao);
CREATE INDEX idx_movimentacoes_estoque ON movimentacoes_estoque (estoque_id, realizado_em);
CREATE INDEX idx_unidades_serializadas_lote ON unidades_serializadas (lote_produto_id);

CREATE VIEW vw_estoque_fefo AS
SELECT e.id AS estoque_id,
       COALESCE(lm.id, lp.id) AS lote_id,
       COALESCE(lm.numero_lote, lp.numero_lote) AS numero_lote,
       COALESCE(lm.validade, lp.validade) AS validade,
       e.quantidade,
       e.localizacao
  FROM estoques e
  LEFT JOIN lotes_materiais lm ON lm.id = e.lote_material_id
  LEFT JOIN lotes_produto lp ON lp.id = e.lote_produto_id
 WHERE COALESCE(lm.status_sanitario, lp.status_sanitario) = 'APROVADO'
 ORDER BY COALESCE(lm.validade, lp.validade);

COMMIT;
