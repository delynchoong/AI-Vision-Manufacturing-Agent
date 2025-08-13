@description('Location for all resources')
param location string = resourceGroup().location

@description('Base name prefix for resources (alphanumeric, 3-20)')
param namePrefix string

@description('SKU for Azure OpenAI (Cognitive Services). Use standard tiers that support OpenAI in the selected region (e.g., S0).')
param openAiSkuName string = 'S0'

@description('App Service Plan SKU (Linux). Examples: B1, P1v3')
param appServiceSkuName string = 'B1'

@description('Python version for App Service Linux')
param pythonVersion string = 'Python|3.12'

@description('Streamlit port')
param streamlitPort int = 8501

@description('Azure OpenAI API version to use from the app')
param azureOpenAiApiVersion string = '2024-08-01-preview'

@description('Azure OpenAI deployment name to use from the app (create separately in the Azure OpenAI Studio)')
param azureOpenAiDeployment string

@minLength(3)
@maxLength(24)
@description('Globally unique storage account name (lowercase, letters and numbers only). If not provided, one will be generated from prefix.')
param storageAccountName string

var tags = {
  project: 'ai-vision-manufacturing-agent'
  environment: 'dev'
}

@description('Enable system-assigned managed identity for the Web App (recommended for future Key Vault / Storage access).')
param enableManagedIdentity bool = false

@description('If true, disable local auth (keys) on Azure OpenAI (forces AAD / MSI usage). Only set true after identity-based auth is wired up.')
param disableOpenAiLocalAuth bool = false

@description('If true, disable public network access on the Storage Account (requires private endpoints / trusted services).')
param restrictStoragePublicNetwork bool = false

@description('If false, shared key access to Storage is disabled (forces Azure AD auth). Leave true until app switched to MSI + RBAC.')
param allowStorageSharedKey bool = true

@description('Optional custom startup command for the Web App (Linux). Example: python -m streamlit run app.py --server.port=8501 . Leave blank for default.')
@minLength(0)
param webAppStartupCommand string = ''

// Storage Account
resource stg 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: storageAccountName
  location: location
  sku: {
    name: 'Standard_LRS'
  }
  kind: 'StorageV2'
  properties: {
    allowBlobPublicAccess: false
    minimumTlsVersion: 'TLS1_2'
    supportsHttpsTrafficOnly: true
    publicNetworkAccess: restrictStoragePublicNetwork ? 'Disabled' : 'Enabled'
    // When allowStorageSharedKey = false, enforce AAD only (Shared Key + SAS disallowed)
    allowSharedKeyAccess: allowStorageSharedKey
  }
  tags: tags
}

// Blob service + container for images (optional container to store uploaded images)
resource stgBlob 'Microsoft.Storage/storageAccounts/blobServices@2023-05-01' = {
  name: 'default'
  parent: stg
  properties: {}
}

resource imagesContainer 'Microsoft.Storage/storageAccounts/blobServices/containers@2023-05-01' = {
  name: 'images'
  parent: stgBlob
  properties: {
    publicAccess: 'None'
  }
}

// Azure OpenAI (Cognitive Services)
resource aoai 'Microsoft.CognitiveServices/accounts@2024-10-01' = {
  name: '${namePrefix}-aoai'
  location: location
  kind: 'OpenAI'
  sku: {
    name: openAiSkuName
  }
  properties: {
    publicNetworkAccess: 'Enabled'
    // Disable local auth if you plan to use managed identity exclusively
    disableLocalAuth: disableOpenAiLocalAuth
  }
  tags: tags
}

// App Service Plan (Linux)
resource plan 'Microsoft.Web/serverfarms@2024-04-01' = {
  name: '${namePrefix}-plan'
  location: location
  sku: {
    name: appServiceSkuName
    tier: contains(appServiceSkuName, 'P') ? 'PremiumV3' : contains(appServiceSkuName, 'B') ? 'Basic' : 'Standard'
    size: appServiceSkuName
    capacity: 1
  }
  properties: {
    reserved: true // Linux
  }
  tags: tags
}

// Web App (Linux) to run Streamlit
resource app 'Microsoft.Web/sites@2024-04-01' = {
  name: '${namePrefix}-app'
  location: location
  // Optional system-assigned managed identity
  identity: enableManagedIdentity ? {
    type: 'SystemAssigned'
  } : null
  properties: {
    httpsOnly: true
    serverFarmId: plan.id
    siteConfig: {
      linuxFxVersion: pythonVersion
      // Custom startup for Streamlit if provided; App Service default entry may not auto-run streamlit
      appCommandLine: empty(webAppStartupCommand) ? null : webAppStartupCommand
      appSettings: [
        { name: 'WEBSITES_PORT', value: string(streamlitPort) }
        { name: 'SCM_DO_BUILD_DURING_DEPLOYMENT', value: '1' }
        // Azure OpenAI settings consumed by the app
        { name: 'AZURE_OPENAI_ENDPOINT', value: aoai.properties.endpoint }
        { name: 'AZURE_OPENAI_API_VERSION', value: azureOpenAiApiVersion }
        { name: 'AZURE_OPENAI_DEPLOYMENT', value: azureOpenAiDeployment }
        // Storage (optional): either use connection string or managed identity with Blob SDK
        // { name: 'AZURE_STORAGE_ACCOUNT', value: stg.name }
        // { name: 'AZURE_STORAGE_BLOB_CONTAINER', value: 'images' }
      ]
    }
  }
  tags: tags
}

// Output useful values
output storageAccountId string = stg.id
output storageBlobEndpoint string = stg.properties.primaryEndpoints.blob
output azureOpenAiEndpoint string = aoai.properties.endpoint
output appServiceName string = app.name
output appServiceDefaultHost string = app.properties.defaultHostName
@description('Principal ID of the Web App system-assigned identity (if enabled).')
output webAppPrincipalId string = enableManagedIdentity ? app.identity.principalId : ''

// Notes / Next Steps:
// - To lock down networking further, add private endpoints for Storage and set aoai.properties.publicNetworkAccess = 'Disabled' after configuring VNet / endpoints.
// - Consider adding a Log Analytics workspace + Diagnostic Settings for Web App & OpenAI for observability.
// - For production scaling, parameterize plan capacity or move to container-based deployment (Azure Container Apps) if Streamlit concurrency is a concern.
